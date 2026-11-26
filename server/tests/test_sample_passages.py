import asyncio

import pytest

from paraphrase_me.application.paraphrasing_service import ParaphrasingService
from paraphrase_me.domain.paraphrasing.models import (
    ParaphraseMode,
    ParaphraseRequest,
    ProviderRequest,
    ProviderResponse,
    RewriteStrength,
    Usage,
)

CASES = [
    (
        "academic",
        "Dr. Ada Lovelace described the Analytical Engine in 1843 and noted that it could "
        "manipulate symbols according to rules.",
        "In 1843, Dr. Ada Lovelace described the Analytical Engine, observing that it could "
        "manipulate symbols by following rules.",
    ),
    (
        "professional",
        "Our team utilized 12 datasets from 2022 and reduced processing time by 35%.",
        "Our team used 12 datasets from 2022, cutting processing time by 35%.",
    ),
    (
        "conversational",
        "I was really hoping we could finish the draft by Friday, but the 20-page review took longer.",
        "I had hoped we could finish the draft by Friday, though the 20-page review took longer.",
    ),
    (
        "technical",
        "The API uses TLS 1.3 and SHA-256; requests over 500 ms are retried twice.",
        "The API relies on TLS 1.3 and SHA-256; requests exceeding 500 ms are retried two times.",
    ),
]


class StaticProvider:
    name = "sample"

    def __init__(self, text: str) -> None:
        self.text = text
        self.requests: list[ProviderRequest] = []

    async def generate(self, request: ProviderRequest) -> ProviderResponse:
        self.requests.append(request)
        return ProviderResponse(text=self.text, usage=Usage(10, 12, 22), model="sample-model")


class NoSleep:
    async def __call__(self, seconds: float) -> None:
        return None


@pytest.mark.parametrize(
    ("kind", "source", "rewrite"),
    CASES,
    ids=[case[0] for case in CASES],
)
def test_sample_passage_keeps_critical_details(kind: str, source: str, rewrite: str) -> None:
    provider = StaticProvider(rewrite)
    service = ParaphrasingService(provider, sleep=NoSleep())

    result = asyncio.run(
        service.paraphrase(
            ParaphraseRequest(
                text=source,
                mode=ParaphraseMode.ACADEMIC,
                strength=RewriteStrength.MODERATE,
            )
        )
    )

    assert result.text == rewrite
    assert result.mode is ParaphraseMode.ACADEMIC
    assert result.strength is RewriteStrength.MODERATE
    assert provider.requests[0].source_text == source
