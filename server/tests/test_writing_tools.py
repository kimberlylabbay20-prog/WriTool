import pytest
from fastapi.testclient import TestClient

from paraphrase_me.api.dependencies import get_writing_tool_service
from paraphrase_me.application.usage import UsageTracker
from paraphrase_me.core.config import get_settings
from paraphrase_me.application.writing_tool_service import WritingToolService
from paraphrase_me.domain.paraphrasing.errors import ProviderTimeoutError
from paraphrase_me.domain.paraphrasing.models import ProviderRequest, ProviderResponse, Usage
from paraphrase_me.domain.writing_tools.models import WritingTool
from paraphrase_me.infrastructure.providers.local_transform import LocalTransformProvider
from paraphrase_me.main import create_app

PASSAGE = (
    "Students utilize approximately 20 sources in 2024. "
    "They recieved feedback from their tutor. "
    "The results demonstrate clear progress."
)


class NoSleep:
    async def __call__(self, seconds: float) -> None:
        return None


class ScriptedProvider:
    name = "scripted_provider"

    def __init__(self, *responses: str, error: Exception | None = None) -> None:
        self.responses = list(responses)
        self.error = error
        self.calls = 0

    async def generate(self, request: ProviderRequest) -> ProviderResponse:
        self.calls += 1
        if self.error is not None:
            raise self.error
        text = self.responses[min(self.calls - 1, len(self.responses) - 1)]
        return ProviderResponse(text=text, usage=Usage(2, 3, 5), model="scripted-model")


def make_client(service: WritingToolService) -> TestClient:
    app = create_app()
    app.dependency_overrides[get_writing_tool_service] = lambda: service
    return TestClient(app)


def local_client() -> TestClient:
    return make_client(
        WritingToolService(LocalTransformProvider(), sleep=NoSleep())
    )


def test_capabilities_lists_all_tools_tones_and_depths() -> None:
    response = local_client().get("/api/v1/writing-tools/capabilities")

    assert response.status_code == 200
    payload = response.json()
    assert payload["tools"] == [
        "grammar",
        "summarization",
        "sentence_rewriting",
        "vocabulary",
        "tone",
    ]
    assert payload["tones"] == [
        "formal",
        "academic",
        "professional",
        "simple",
        "conversational",
    ]
    assert payload["depths"] == ["short", "detailed"]
    assert payload["provider"] == get_settings().provider_name


def test_grammar_identifies_issues_and_returns_corrected_text() -> None:
    response = local_client().post(
        "/api/v1/writing-tools/grammar",
        json={"text": "The teacher teh report was recieved. The the class agreed."},
    )

    assert response.status_code == 200
    payload = response.json()
    assert "teh" in [issue["original"] for issue in payload["issues"]]
    assert "teh" not in payload["text"]
    assert "received" in payload["text"]
    assert all(issue["explanation"] for issue in payload["issues"])
    assert payload["usage"]["total_tokens"] > 0


def test_grammar_reports_clean_text_without_inventing_changes() -> None:
    clean = "The students read three chapters before the discussion."
    response = local_client().post(
        "/api/v1/writing-tools/grammar", json={"text": clean}
    )

    assert response.status_code == 200
    payload = response.json()
    assert payload["text"] == clean
    assert payload["issues"] == []
    assert "No grammar issues" in payload["warnings"][0]


def test_summarization_returns_short_detailed_ideas_and_points() -> None:
    response = local_client().post(
        "/api/v1/writing-tools/summarize",
        json={"text": PASSAGE, "depth": "detailed"},
    )

    assert response.status_code == 200
    payload = response.json()
    assert payload["short"]
    assert payload["detailed"]
    assert len(payload["short"]) <= len(payload["detailed"])
    assert len(payload["main_ideas"]) >= 1
    assert len(payload["key_points"]) >= 1
    assert all(item for item in payload["main_ideas"] + payload["key_points"])


def test_sentence_rewriting_offers_alternatives_for_selected_sentence() -> None:
    selected = "They recieved feedback from their tutor."
    response = local_client().post(
        "/api/v1/writing-tools/sentences",
        json={"text": PASSAGE, "sentence": selected},
    )

    assert response.status_code == 200
    payload = response.json()
    assert payload["sentence"] == selected
    assert payload["passage"] == PASSAGE
    assert len(payload["alternatives"]) >= 2
    assert len(set(payload["alternatives"])) == len(payload["alternatives"])
    assert all(option for option in payload["alternatives"])


def test_vocabulary_respects_selected_tone() -> None:
    client = local_client()
    simple = client.post(
        "/api/v1/writing-tools/vocabulary",
        json={"text": "Students utilize numerous sources.", "tone": "simple"},
    )
    formal = client.post(
        "/api/v1/writing-tools/vocabulary",
        json={"text": "Students use many sources.", "tone": "formal"},
    )

    assert simple.status_code == 200
    assert formal.status_code == 200
    assert "use" in simple.json()["text"]
    assert "utilize" in formal.json()["text"]
    assert simple.json()["suggestions"]
    assert formal.json()["suggestions"]


def test_tone_adjustment_supports_every_tone() -> None:
    client = local_client()
    for tone in ("formal", "academic", "professional", "simple", "conversational"):
        response = client.post(
            "/api/v1/writing-tools/tone", json={"text": PASSAGE, "tone": tone}
        )
        assert response.status_code == 200, tone
        payload = response.json()
        assert payload["tone"] == tone
        assert payload["text"]
        assert "20" in payload["text"]


def test_compare_highlights_only_meaningful_changes() -> None:
    original = "Students use 20 sources in 2024."
    revised = "Students use 30 sources in 2024."
    response = local_client().post(
        "/api/v1/writing-tools/compare",
        json={"original": original, "revised": revised},
    )

    assert response.status_code == 200
    payload = response.json()
    assert payload["original"] == original
    assert payload["revised"] == revised
    assert payload["has_changes"] is True
    assert payload["added"] >= 1
    assert payload["removed"] >= 1
    marked = [part for part in payload["segments"] if part["meaningful"]]
    assert marked
    assert {part["type"] for part in marked} == {"added", "removed"}


def test_compare_ignores_punctuation_only_changes() -> None:
    response = local_client().post(
        "/api/v1/writing-tools/compare",
        json={"original": "The results are clear", "revised": "The results are clear."},
    )

    assert response.status_code == 200
    payload = response.json()
    assert payload["has_changes"] is False
    assert payload["added"] == 0
    assert payload["removed"] == 0


def test_invalid_payloads_are_rejected() -> None:
    client = local_client()

    empty = client.post("/api/v1/writing-tools/grammar", json={"text": "   "})
    invalid_tone = client.post(
        "/api/v1/writing-tools/tone", json={"text": PASSAGE, "tone": "unknown"}
    )
    unknown_sentence = client.post(
        "/api/v1/writing-tools/sentences",
        json={"text": PASSAGE, "sentence": "A sentence that is not in the passage."},
    )
    missing_revision = client.post(
        "/api/v1/writing-tools/compare", json={"original": PASSAGE, "revised": ""}
    )

    assert empty.status_code == 422
    assert invalid_tone.status_code == 422
    assert unknown_sentence.status_code == 422
    assert unknown_sentence.json()["error"]["code"] == "INVALID_TOOL_INPUT"
    assert missing_revision.status_code == 422


def test_malformed_tool_output_is_retried_with_a_hint() -> None:
    valid = (
        "<<<CORRECTED\nStudents use 20 sources.\nCORRECTED>>>\n"
        "<<<ISSUE\nutilize :: use :: Plainer wording.\nISSUE>>>"
    )
    provider = ScriptedProvider("unstructured output", valid)
    service = WritingToolService(provider, usage=UsageTracker(), sleep=NoSleep())
    response = make_client(service).post(
        "/api/v1/writing-tools/grammar",
        json={"text": "Students utilize 20 sources."},
    )

    assert response.status_code == 200
    assert provider.calls == 2
    assert response.json()["text"] == "Students use 20 sources."
    assert service.usage.snapshot()["retries"] == 1


def test_invalid_tool_output_is_rejected_after_retries() -> None:
    service = WritingToolService(
        ScriptedProvider("no labelled blocks"),
        max_retries=0,
        sleep=NoSleep(),
    )
    response = make_client(service).post(
        "/api/v1/writing-tools/summarize", json={"text": PASSAGE}
    )

    assert response.status_code == 502
    assert response.json()["error"]["code"] == "TOOL_OUTPUT_REJECTED"


def test_provider_timeout_is_mapped_to_safe_error() -> None:
    service = WritingToolService(
        ScriptedProvider(error=ProviderTimeoutError("temporary")),
        max_retries=0,
        sleep=NoSleep(),
    )
    response = make_client(service).post(
        "/api/v1/writing-tools/vocabulary", json={"text": PASSAGE}
    )

    assert response.status_code == 504
    assert response.json()["error"]["code"] == "PROVIDER_TIMEOUT"


def test_service_rejects_new_facts_in_results() -> None:
    from paraphrase_me.application.writing_tool_service import _check_result
    from paraphrase_me.domain.writing_tools.errors import ToolOutputError
    from paraphrase_me.domain.writing_tools.models import (
        ToolRequest,
        ToneResult,
        WritingTone,
    )

    request = ToolRequest(
        text="The team published results in 2024.",
        tool=WritingTool.TONE,
        tone=WritingTone.FORMAL,
    )
    result = ToneResult("The team published results in 1998.", WritingTone.FORMAL)

    try:
        _check_result(request, result)
    except ToolOutputError as error:
        assert "introduced details" in error.message
    else:
        raise AssertionError("A changed date should be rejected")


_WRITING_SAMPLES = (
    (
        "academic",
        "The study demonstrates that students utilize numerous sources. "
        "The findings suggest clear progress in 2024.",
    ),
    (
        "professional email",
        "Please utilize the attached file when you begin the review. "
        "We demonstrate the results on Friday.",
    ),
    (
        "conversational note",
        "We utilize a lot of notes when we study. It really helps us get ready.",
    ),
    (
        "technical report",
        "The API utilizes TLS 1.3 and processes 500 requests per second. "
        "Latency demonstrates stable behavior.",
    ),
)


@pytest.mark.parametrize(("kind", "text"), _WRITING_SAMPLES)
def test_every_tool_handles_different_writing_types(kind: str, text: str) -> None:
    client = local_client()
    endpoints = (
        ("/grammar", {"text": text}),
        ("/summarize", {"text": text, "depth": "detailed"}),
        ("/sentences", {"text": text}),
        ("/vocabulary", {"text": text, "tone": "professional"}),
        ("/tone", {"text": text, "tone": "conversational"}),
        (
            "/compare",
            {"original": text, "revised": f"{text} This final sentence adds context."},
        ),
    )

    for endpoint, payload in endpoints:
        response = client.post(f"/api/v1/writing-tools{endpoint}", json=payload)
        assert response.status_code == 200, (kind, endpoint, response.text)
        body = response.json()
        if endpoint == "/summarize":
            assert body["short"] and body["detailed"]
            assert body["main_ideas"] and body["key_points"]
        elif endpoint == "/compare":
            assert body["has_changes"] is True
        elif endpoint == "/sentences":
            assert len(body["alternatives"]) >= 2
        else:
            assert body["text"], (kind, endpoint)
