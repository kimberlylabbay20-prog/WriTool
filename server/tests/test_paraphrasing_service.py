import asyncio

import pytest

from paraphrase_me.application.paraphrasing_service import ParaphrasingService
from paraphrase_me.application.usage import UsageTracker
from paraphrase_me.domain.paraphrasing.errors import (
    InputValidationError,
    OutputValidationError,
    ProviderAuthError,
    ProviderTimeoutError,
)
from paraphrase_me.domain.paraphrasing.models import (
    ParaphraseMode,
    ParaphraseRequest,
    ProviderRequest,
    ProviderResponse,
    RewriteStrength,
    Usage,
)

SOURCE = "Students utilize approximately 20 sources in 2024."
VALID = "In 2024, around 20 sources were used by the students."


class FakeProvider:
    name = "fake"

    def __init__(
        self,
        outputs: list[str] | None = None,
        errors: list[Exception] | None = None,
    ) -> None:
        self.outputs = outputs or [VALID]
        self.errors = errors or []
        self.requests: list[ProviderRequest] = []
        self.calls = 0

    async def generate(self, request: ProviderRequest) -> ProviderResponse:
        self.requests.append(request)
        index = self.calls
        self.calls += 1
        if index < len(self.errors):
            raise self.errors[index]
        text = self.outputs[min(index, len(self.outputs) - 1)]
        return ProviderResponse(text=text, usage=Usage(3, 4, 7), model="fake-model")


class SleepSpy:
    def __init__(self) -> None:
        self.delays: list[float] = []

    async def __call__(self, seconds: float) -> None:
        self.delays.append(seconds)


def make_request() -> ParaphraseRequest:
    return ParaphraseRequest(
        text=SOURCE,
        mode=ParaphraseMode.ACADEMIC,
        strength=RewriteStrength.EXTENSIVE,
    )


def test_service_uses_requested_mode_and_tracks_usage() -> None:
    provider = FakeProvider()
    usage = UsageTracker()
    service = ParaphrasingService(provider, usage=usage, sleep=SleepSpy())

    result = asyncio.run(service.paraphrase(make_request()))

    assert result.text == VALID
    assert result.mode is ParaphraseMode.ACADEMIC
    assert result.strength is RewriteStrength.EXTENSIVE
    assert result.provider == "fake"
    assert result.usage.total_tokens == 7
    assert provider.requests[0].mode is ParaphraseMode.ACADEMIC
    assert provider.requests[0].strength is RewriteStrength.EXTENSIVE
    assert "academic" in provider.requests[0].user_prompt
    assert usage.snapshot()["successes"] == 1


def test_input_validation_rejects_empty_text() -> None:
    service = ParaphrasingService(FakeProvider())

    with pytest.raises(InputValidationError):
        asyncio.run(service.paraphrase(ParaphraseRequest(text="   ")))


def test_unchanged_output_is_rejected_without_retry() -> None:
    provider = FakeProvider(outputs=[SOURCE, VALID])
    sleep = SleepSpy()
    usage = UsageTracker()
    service = ParaphrasingService(
        provider,
        usage=usage,
        max_retries=1,
        retry_delay_seconds=0.25,
        sleep=sleep,
    )

    with pytest.raises(OutputValidationError):
        asyncio.run(service.paraphrase(make_request()))

    assert provider.calls == 1
    assert sleep.delays == []
    assert usage.snapshot()["retries"] == 0


def test_transient_timeout_is_retried_then_succeeds() -> None:
    provider = FakeProvider(
        outputs=[VALID],
        errors=[ProviderTimeoutError("temporary")],
    )
    sleep = SleepSpy()
    usage = UsageTracker()
    service = ParaphrasingService(
        provider,
        usage=usage,
        max_retries=1,
        retry_delay_seconds=0.5,
        sleep=sleep,
    )

    result = asyncio.run(service.paraphrase(make_request()))

    assert result.text == VALID
    assert provider.calls == 2
    assert sleep.delays == [0.5]
    assert usage.snapshot()["failures"] == 1
    assert usage.snapshot()["retries"] == 1


def test_credentials_error_is_not_retried() -> None:
    provider = FakeProvider(errors=[ProviderAuthError("bad credentials")])
    service = ParaphrasingService(provider, max_retries=3, sleep=SleepSpy())

    with pytest.raises(ProviderAuthError):
        asyncio.run(service.paraphrase(make_request()))

    assert provider.calls == 1


def test_output_dropping_a_protected_fact_is_rejected() -> None:
    provider = FakeProvider(outputs=["Students use about 20 sources."])
    service = ParaphrasingService(provider, max_retries=0, sleep=SleepSpy())

    with pytest.raises(OutputValidationError):
        asyncio.run(service.paraphrase(make_request()))
