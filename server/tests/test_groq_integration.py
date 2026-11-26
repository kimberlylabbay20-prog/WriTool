import asyncio
import json

import httpx
import pytest
from pydantic import ValidationError

from paraphrase_me.application.output_validation import validate_output
from paraphrase_me.application.prompts import PromptBuilder
from paraphrase_me.core.config import Settings
from paraphrase_me.domain.paraphrasing.errors import (
    ProviderAuthError,
    ProviderConfigurationError,
    ProviderRateLimitError,
    ProviderResponseError,
    ProviderTimeoutError,
    ProviderUnavailableError,
)
from paraphrase_me.domain.paraphrasing.models import (
    ParaphraseMode,
    ParaphraseRequest,
    ProviderRequest,
    RewriteStrength,
)
from paraphrase_me.infrastructure.providers import (
    GroqProvider,
    build_provider,
)
from paraphrase_me.application.paraphrasing_service import ParaphrasingService

MODEL = "openai/gpt-oss-120b"
BASE_URL = "https://api.groq.com/openai/v1"
SOURCE = "Students utilize approximately 20 sources in 2024."
RESULT = "Around 20 sources were used by students in 2024."


def make_provider_request() -> ProviderRequest:
    return ProviderRequest(
        system_prompt="Return only the rewritten passage.",
        user_prompt=f"Rewrite this: {SOURCE}",
        source_text=SOURCE,
        mode=ParaphraseMode.ACADEMIC,
        strength=RewriteStrength.MODERATE,
        max_output_tokens=1200,
        temperature=0.6,
    )


def make_settings(**overrides: object) -> Settings:
    values: dict[str, object] = {
        "_env_file": None,
        "paraphrase_provider": "groq",
        "paraphrase_model": MODEL,
        "paraphrase_base_url": BASE_URL,
        "paraphrase_api_key": "test-key",
    }
    values.update(overrides)
    return Settings(**values)  # type: ignore[arg-type]


def test_groq_settings_require_key() -> None:
    with pytest.raises(ValidationError, match="PARAPHRASE_API_KEY"):
        make_settings(paraphrase_api_key="")


def test_groq_settings_default_to_groq_base_url() -> None:
    settings = make_settings(paraphrase_base_url="")

    assert settings.provider_name == "groq"
    assert settings.provider_model == MODEL
    assert settings.provider_base_url == BASE_URL


def test_build_provider_selects_groq() -> None:
    provider = build_provider(make_settings())

    assert isinstance(provider, GroqProvider)
    assert provider.name == "groq"
    assert provider.model == MODEL
    assert provider.base_url == BASE_URL
    assert provider.reasoning_effort == "low"
    assert provider.include_reasoning is False
    assert provider.use_completion_tokens_key is True


def test_build_provider_rejects_missing_key_without_local_fallback() -> None:
    settings = Settings.model_construct(
        paraphrase_provider="groq",
        paraphrase_model=MODEL,
        paraphrase_base_url=BASE_URL,
        paraphrase_api_key="",
        ai_provider="none",
        ai_api_key="",
        ai_model="",
        provider_timeout_seconds=20.0,
    )

    with pytest.raises(ProviderConfigurationError, match="PARAPHRASE_API_KEY"):
        build_provider(settings)


def test_groq_request_payload_and_response_parsing() -> None:
    captured: dict[str, object] = {}

    def handler(request: httpx.Request) -> httpx.Response:
        captured["url"] = str(request.url)
        captured["authorization"] = request.headers.get("authorization")
        captured["body"] = json.loads(request.content)
        return httpx.Response(
            200,
            json={
                "id": "req-groq-1",
                "model": MODEL,
                "choices": [
                    {
                        "message": {
                            "role": "assistant",
                            "content": RESULT,
                            "reasoning": "Internal reasoning that must not be displayed.",
                        }
                    }
                ],
                "usage": {
                    "prompt_tokens": 12,
                    "completion_tokens": 9,
                    "total_tokens": 21,
                },
            },
        )

    async def scenario() -> object:
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            provider = GroqProvider(
                base_url=f"{BASE_URL}/",
                api_key="test-key",
                model=MODEL,
                client=client,
            )
            return await provider.generate(make_provider_request())

    result = asyncio.run(scenario())
    body = captured["body"]
    assert isinstance(body, dict)

    assert captured["url"] == f"{BASE_URL}/chat/completions"
    assert captured["authorization"] == "Bearer test-key"
    assert body["model"] == MODEL
    assert body["messages"][0] == {
        "role": "system",
        "content": "Return only the rewritten passage.",
    }
    assert body["messages"][1]["role"] == "user"
    assert SOURCE in body["messages"][1]["content"]
    assert body["temperature"] == 0.6
    assert body["reasoning_effort"] == "low"
    assert body["include_reasoning"] is False
    assert body["max_completion_tokens"] == 1200
    assert "max_tokens" not in body
    assert "top_p" not in body
    assert "reasoning_format" not in body

    assert result.text == RESULT
    assert "Internal reasoning" not in result.text
    assert result.usage.total_tokens == 21
    assert result.request_id == "req-groq-1"


@pytest.mark.parametrize(
    ("status_code", "expected_error"),
    [
        (401, ProviderAuthError),
        (429, ProviderRateLimitError),
        (503, ProviderUnavailableError),
    ],
)
def test_groq_provider_maps_errors_safely(
    status_code: int, expected_error: type[Exception]
) -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(status_code, json={"error": "secret provider detail"})

    async def scenario() -> object:
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            provider = GroqProvider(
                base_url=BASE_URL,
                api_key="test-key",
                model=MODEL,
                client=client,
            )
            return await provider.generate(make_provider_request())

    with pytest.raises(expected_error) as error:
        asyncio.run(scenario())

    assert "secret provider detail" not in str(error.value)


def test_groq_provider_maps_timeouts() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.TimeoutException("too slow")

    async def scenario() -> object:
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            provider = GroqProvider(
                base_url=BASE_URL,
                api_key="test-key",
                model=MODEL,
                client=client,
            )
            return await provider.generate(make_provider_request())

    with pytest.raises(ProviderTimeoutError):
        asyncio.run(scenario())


def test_groq_empty_content_is_rejected() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(
            200,
            json={"choices": [{"message": {"content": ""}}], "model": MODEL},
        )

    async def scenario() -> object:
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            provider = GroqProvider(
                base_url=BASE_URL,
                api_key="test-key",
                model=MODEL,
                client=client,
            )
            return await provider.generate(make_provider_request())

    with pytest.raises(ProviderResponseError):
        asyncio.run(scenario())


def test_groq_unavailable_does_not_fall_back_to_local_rules() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(503, json={"error": "unavailable"})

    async def scenario() -> object:
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            provider = GroqProvider(
                base_url=BASE_URL,
                api_key="test-key",
                model=MODEL,
                client=client,
            )
            service = ParaphrasingService(provider, max_retries=0)
            return await service.paraphrase(
                ParaphraseRequest(text=SOURCE, mode=ParaphraseMode.ACADEMIC)
            )

    with pytest.raises(ProviderUnavailableError):
        asyncio.run(scenario())


def test_prompts_cover_all_modes_and_strengths() -> None:
    builder = PromptBuilder()
    guidance: set[str] = set()
    strength_guidance: set[str] = set()

    for mode in ParaphraseMode:
        request = ParaphraseRequest(text=SOURCE, mode=mode)
        prompt = builder.build(request)
        assert f"Mode: {mode.value}." in prompt.user_prompt
        assert SOURCE in prompt.user_prompt
        assert "same language" in prompt.user_prompt
        assert "Do not merely add an introductory phrase" in prompt.system_prompt
        guidance.add(prompt.user_prompt)

    for strength in RewriteStrength:
        request = ParaphraseRequest(text=SOURCE, strength=strength)
        prompt = builder.build(request)
        assert f"Strength: {strength.value}." in prompt.user_prompt
        strength_guidance.add(prompt.user_prompt)
        assert prompt.temperature == {
            RewriteStrength.LIGHT: 0.5,
            RewriteStrength.MODERATE: 0.6,
            RewriteStrength.EXTENSIVE: 0.7,
        }[strength]

    assert len(guidance) == len(ParaphraseMode)
    assert len(strength_guidance) == len(RewriteStrength)


@pytest.mark.parametrize(
    "candidate",
    [
        SOURCE,
        f"Stated concisely, {SOURCE[0].lower()}{SOURCE[1:]}",
        "Students use about 20 sources in 2024.",
        "Rewritten text: Around 20 sources were used by students in 2024.",
    ],
)
def test_output_validation_rejects_superficial_or_malformed_results(candidate: str) -> None:
    check = validate_output(candidate, SOURCE)

    assert not check.is_valid
    assert check.reason


def test_output_validation_accepts_meaningful_rewrite() -> None:
    source = (
        "Although the policy was introduced to reduce delays, which had affected many "
        "applicants, the new procedure created additional steps that were difficult to follow."
    )
    candidate = (
        "The new procedure introduced extra steps that were hard to follow, even though it was "
        "meant to cut delays that had affected many applicants."
    )

    check = validate_output(candidate, source)

    assert check.is_valid


def test_output_validation_accepts_natural_paraphrase_with_synonyms() -> None:
    source = (
        "Many students use online tools to check their writing. "
        "These tools can help them find errors and improve clarity."
    )
    candidate = (
        "Online tools can help learners spot mistakes in their writing and make it clearer."
    )

    check = validate_output(candidate, source)

    assert check.is_valid


def test_output_validation_rejects_missing_details() -> None:
    source = (
        "Many students use online tools to check their writing. "
        "These tools can help them find errors and improve clarity."
    )
    candidate = (
        "Many people use digital resources for different everyday tasks at school and at home."
    )

    check = validate_output(candidate, source)

    assert not check.is_valid
    assert check.reason == "The result omitted substantial details from the source."


def test_output_validation_rejects_synonym_only_changes() -> None:
    source = "Students utilize approximately 20 sources in 2024."
    candidate = "Students use about 20 sources in 2024."

    check = validate_output(candidate, source)

    assert not check.is_valid
    assert check.reason and "only changed a few words" in check.reason


def test_output_validation_rejects_prefix_only_changes() -> None:
    source = "Students utilize approximately 20 sources in 2024."
    candidate = f"Stated concisely, {source[0].lower()}{source[1:]}"

    check = validate_output(candidate, source)

    assert not check.is_valid
    assert check.reason and "only added words around" in check.reason
