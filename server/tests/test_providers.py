import asyncio
import json

import httpx
import pytest

from paraphrase_me.domain.paraphrasing.errors import (
    ProviderAuthError,
    ProviderTimeoutError,
)
from paraphrase_me.domain.paraphrasing.models import (
    ParaphraseMode,
    ProviderRequest,
    RewriteStrength,
)
from paraphrase_me.infrastructure.providers import (
    LocalTransformProvider,
    OpenAICompatibleProvider,
)

SOURCE = "Students utilize approximately 20 sources in 2024."
RESULT = "In 2024, around 20 sources were used by the students."


def make_provider_request() -> ProviderRequest:
    return ProviderRequest(
        system_prompt="Return only the rewrite.",
        user_prompt=f"Rewrite this: {SOURCE}",
        source_text=SOURCE,
        mode=ParaphraseMode.SIMPLE,
        strength=RewriteStrength.MODERATE,
        max_output_tokens=200,
        temperature=0.4,
    )


def test_local_transform_preserves_facts() -> None:
    result = asyncio.run(LocalTransformProvider().generate(make_provider_request()))

    assert "20" in result.text
    assert "2024" in result.text
    assert "use" in result.text
    assert "about" in result.text
    assert result.usage.total_tokens > 0
    assert result.model == "local-rules-v1"


def test_openai_compatible_provider_parses_payload_and_usage() -> None:
    captured: dict[str, object] = {}

    def handler(request: httpx.Request) -> httpx.Response:
        captured["body"] = json.loads(request.content)
        captured["authorization"] = request.headers.get("authorization")
        return httpx.Response(
            200,
            json={
                "id": "req-1",
                "model": "test-model",
                "choices": [{"message": {"content": f"```text\n{RESULT}\n```"}}],
                "usage": {
                    "prompt_tokens": 3,
                    "completion_tokens": 4,
                    "total_tokens": 7,
                },
            },
        )

    async def scenario() -> object:
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            provider = OpenAICompatibleProvider(
                base_url="https://example.test/v1/",
                api_key="test-key",
                model="test-model",
                client=client,
            )
            return await provider.generate(make_provider_request())

    result = asyncio.run(scenario())
    body = captured["body"]

    assert isinstance(body, dict)
    assert body["model"] == "test-model"
    assert body["messages"][0]["role"] == "system"
    assert SOURCE in body["messages"][1]["content"]
    assert captured["authorization"] == "Bearer test-key"
    assert result.text == RESULT
    assert result.usage.total_tokens == 7
    assert result.request_id == "req-1"


def test_openai_compatible_provider_maps_auth_errors_safely() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(401, json={"error": "secret provider detail"})

    async def scenario() -> object:
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            provider = OpenAICompatibleProvider(
                base_url="https://example.test/v1",
                api_key="test-key",
                model="test-model",
                client=client,
            )
            return await provider.generate(make_provider_request())

    with pytest.raises(ProviderAuthError) as error:
        asyncio.run(scenario())

    assert "secret provider detail" not in str(error.value)


def test_openai_compatible_provider_maps_timeouts() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.TimeoutException("too slow")

    async def scenario() -> object:
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            provider = OpenAICompatibleProvider(
                base_url="https://example.test/v1",
                api_key="test-key",
                model="test-model",
                client=client,
            )
            return await provider.generate(make_provider_request())

    with pytest.raises(ProviderTimeoutError):
        asyncio.run(scenario())
