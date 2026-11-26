from fastapi.testclient import TestClient

from paraphrase_me.api.dependencies import get_paraphrasing_service
from paraphrase_me.application.paraphrasing_service import ParaphrasingService
from paraphrase_me.application.usage import UsageTracker
from paraphrase_me.domain.paraphrasing.errors import ProviderTimeoutError
from paraphrase_me.domain.paraphrasing.models import (
    ProviderRequest,
    ProviderResponse,
    Usage,
)
from paraphrase_me.main import create_app

SOURCE = "Students utilize approximately 20 sources in 2024."
RESULT = "In 2024, around 20 sources were used by the students."


class StaticProvider:
    name = "test_provider"

    def __init__(self, error: Exception | None = None) -> None:
        self.error = error

    async def generate(self, request: ProviderRequest) -> ProviderResponse:
        if self.error is not None:
            raise self.error
        return ProviderResponse(text=RESULT, usage=Usage(3, 4, 7), model="test-model")


class NoSleep:
    async def __call__(self, seconds: float) -> None:
        return None


def make_client(service: ParaphrasingService) -> TestClient:
    app = create_app()
    app.dependency_overrides[get_paraphrasing_service] = lambda: service
    return TestClient(app)


def test_paraphrase_endpoint_returns_verified_result() -> None:
    usage = UsageTracker()
    service = ParaphrasingService(StaticProvider(), usage=usage, sleep=NoSleep())
    client = make_client(service)

    response = client.post(
        "/api/v1/paraphrase",
        json={"text": SOURCE, "mode": "academic", "strength": "extensive"},
    )

    assert response.status_code == 200
    payload = response.json()
    assert payload["text"] == RESULT
    assert payload["mode"] == "academic"
    assert payload["strength"] == "extensive"
    assert payload["provider"] == "test_provider"
    assert payload["usage"]["total_tokens"] == 7
    assert payload["warnings"] == []


def test_paraphrase_endpoint_rejects_invalid_payloads() -> None:
    client = make_client(ParaphrasingService(StaticProvider(), sleep=NoSleep()))

    empty = client.post("/api/v1/paraphrase", json={"text": "   "})
    invalid_mode = client.post(
        "/api/v1/paraphrase",
        json={"text": SOURCE, "mode": "unknown"},
    )

    assert empty.status_code == 422
    assert invalid_mode.status_code == 422


def test_capabilities_endpoint_lists_modes_and_strengths() -> None:
    client = make_client(ParaphrasingService(StaticProvider(), sleep=NoSleep()))

    response = client.get("/api/v1/paraphrase/capabilities")

    assert response.status_code == 200
    payload = response.json()
    assert payload["modes"] == [
        "standard",
        "academic",
        "simple",
        "formal",
        "fluent",
        "shorter",
        "expanded",
        "creative",
    ]
    assert payload["strengths"] == ["light", "moderate", "extensive"]
    assert isinstance(payload["provider"], str)
    assert isinstance(payload["max_input_chars"], int)


def test_usage_endpoint_reports_tracked_requests() -> None:
    usage = UsageTracker()
    service = ParaphrasingService(StaticProvider(), usage=usage, sleep=NoSleep())
    client = make_client(service)

    assert client.post("/api/v1/paraphrase", json={"text": SOURCE}).status_code == 200

    response = client.get("/api/v1/usage")

    assert response.status_code == 200
    payload = response.json()
    assert payload["requests"] == 1
    assert payload["successes"] == 1
    assert payload["total_tokens"] == 7
    assert payload["by_provider"]["test_provider"]["requests"] == 1


def test_provider_timeout_is_mapped_to_safe_error() -> None:
    provider = StaticProvider(ProviderTimeoutError("temporary"))
    service = ParaphrasingService(provider, max_retries=0, sleep=NoSleep())
    client = make_client(service)

    response = client.post("/api/v1/paraphrase", json={"text": SOURCE})

    assert response.status_code == 504
    assert response.json()["error"]["code"] == "PROVIDER_TIMEOUT"
