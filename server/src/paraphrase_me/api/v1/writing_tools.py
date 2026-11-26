from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field

from paraphrase_me.api.dependencies import get_writing_tool_service
from paraphrase_me.application.writing_tool_service import WritingToolService
from paraphrase_me.core.config import Settings, get_settings
from paraphrase_me.domain.writing_tools.errors import ToolOutputError
from paraphrase_me.domain.writing_tools.models import (
    ComparisonResult,
    GrammarResult,
    SentenceRewriteResult,
    SummaryDepth,
    SummaryResult,
    ToneResult,
    ToolRequest,
    ToolResponse,
    VocabularyResult,
    WritingTool,
    WritingTone,
)

router = APIRouter(tags=["writing-tools"])


class TextPayload(BaseModel):
    text: str = Field(min_length=1, max_length=8000)


class SummaryPayload(TextPayload):
    depth: SummaryDepth = SummaryDepth.SHORT


class SentencePayload(TextPayload):
    sentence: str | None = None


class TonePayload(TextPayload):
    tone: WritingTone = WritingTone.PROFESSIONAL


class VocabularyPayload(TonePayload):
    pass


class ComparePayload(BaseModel):
    original: str = Field(min_length=1, max_length=8000)
    revised: str = Field(min_length=1, max_length=8000)


class UsageModel(BaseModel):
    prompt_tokens: int
    completion_tokens: int
    total_tokens: int
    requests: int


class ToolMetadata(BaseModel):
    provider: str
    model: str | None
    usage: UsageModel
    warnings: list[str]


class GrammarIssueModel(BaseModel):
    original: str
    suggestion: str
    explanation: str


class GrammarResponse(ToolMetadata):
    text: str
    issues: list[GrammarIssueModel]


class SummaryResponse(ToolMetadata):
    short: str
    detailed: str
    main_ideas: list[str]
    key_points: list[str]


class SentenceResponse(ToolMetadata):
    sentence: str
    passage: str
    alternatives: list[str]


class VocabularySuggestionModel(BaseModel):
    original: str
    suggestion: str
    reason: str


class VocabularyResponse(ToolMetadata):
    text: str
    suggestions: list[VocabularySuggestionModel]


class ToneResponse(ToolMetadata):
    text: str
    tone: WritingTone


class ComparisonSegmentModel(BaseModel):
    type: str
    text: str
    meaningful: bool


class CompareResponse(BaseModel):
    original: str
    revised: str
    segments: list[ComparisonSegmentModel]
    added: int
    removed: int
    has_changes: bool


class CapabilitiesResponse(BaseModel):
    tools: list[str]
    tones: list[str]
    depths: list[str]
    provider: str
    max_input_chars: int


@router.get("/writing-tools/capabilities", response_model=CapabilitiesResponse)
def capabilities(settings: Settings = Depends(get_settings)) -> CapabilitiesResponse:
    return CapabilitiesResponse(
        tools=[tool.value for tool in WritingTool],
        tones=[tone.value for tone in WritingTone],
        depths=[depth.value for depth in SummaryDepth],
        provider=settings.provider_name,
        max_input_chars=settings.max_input_chars,
    )


@router.post("/writing-tools/grammar", response_model=GrammarResponse)
async def improve_grammar(
    payload: TextPayload,
    service: WritingToolService = Depends(get_writing_tool_service),
) -> GrammarResponse:
    response = await _run(service, WritingTool.GRAMMAR, payload.text)
    if not isinstance(response.result, GrammarResult):
        raise ToolOutputError("The writing tool returned an unexpected result.")
    return GrammarResponse(
        **_metadata(response),
        text=response.result.corrected_text,
        issues=[
            GrammarIssueModel(
                original=issue.original,
                suggestion=issue.suggestion,
                explanation=issue.explanation,
            )
            for issue in response.result.issues
        ],
    )


@router.post("/writing-tools/summarize", response_model=SummaryResponse)
async def summarize(
    payload: SummaryPayload,
    service: WritingToolService = Depends(get_writing_tool_service),
) -> SummaryResponse:
    response = await _run(
        service,
        WritingTool.SUMMARIZATION,
        payload.text,
        depth=payload.depth,
    )
    if not isinstance(response.result, SummaryResult):
        raise ToolOutputError("The writing tool returned an unexpected result.")
    return SummaryResponse(
        **_metadata(response),
        short=response.result.short,
        detailed=response.result.detailed,
        main_ideas=list(response.result.main_ideas),
        key_points=list(response.result.key_points),
    )


@router.post("/writing-tools/sentences", response_model=SentenceResponse)
async def rewrite_sentences(
    payload: SentencePayload,
    service: WritingToolService = Depends(get_writing_tool_service),
) -> SentenceResponse:
    response = await _run(
        service,
        WritingTool.SENTENCE_REWRITING,
        payload.text,
        sentence=payload.sentence or "",
    )
    if not isinstance(response.result, SentenceRewriteResult):
        raise ToolOutputError("The writing tool returned an unexpected result.")
    return SentenceResponse(
        **_metadata(response),
        sentence=response.result.sentence,
        passage=response.result.passage,
        alternatives=list(response.result.alternatives),
    )


@router.post("/writing-tools/vocabulary", response_model=VocabularyResponse)
async def enhance_vocabulary(
    payload: VocabularyPayload,
    service: WritingToolService = Depends(get_writing_tool_service),
) -> VocabularyResponse:
    response = await _run(
        service,
        WritingTool.VOCABULARY,
        payload.text,
        tone=payload.tone,
    )
    if not isinstance(response.result, VocabularyResult):
        raise ToolOutputError("The writing tool returned an unexpected result.")
    return VocabularyResponse(
        **_metadata(response),
        text=response.result.text,
        suggestions=[
            VocabularySuggestionModel(
                original=item.original,
                suggestion=item.suggestion,
                reason=item.reason,
            )
            for item in response.result.suggestions
        ],
    )


@router.post("/writing-tools/tone", response_model=ToneResponse)
async def adjust_tone(
    payload: TonePayload,
    service: WritingToolService = Depends(get_writing_tool_service),
) -> ToneResponse:
    response = await _run(
        service,
        WritingTool.TONE,
        payload.text,
        tone=payload.tone,
    )
    if not isinstance(response.result, ToneResult):
        raise ToolOutputError("The writing tool returned an unexpected result.")
    return ToneResponse(
        **_metadata(response),
        text=response.result.text,
        tone=response.result.tone,
    )


@router.post("/writing-tools/compare", response_model=CompareResponse)
def compare(
    payload: ComparePayload,
    service: WritingToolService = Depends(get_writing_tool_service),
) -> CompareResponse:
    result = service.compare(payload.original, payload.revised)
    return _to_comparison_response(result)


async def _run(
    service: WritingToolService,
    tool: WritingTool,
    text: str,
    *,
    depth: SummaryDepth | None = None,
    tone: WritingTone | None = None,
    sentence: str = "",
) -> ToolResponse:
    return await service.run(
        ToolRequest(
            text=text,
            tool=tool,
            depth=depth or SummaryDepth.SHORT,
            tone=tone or WritingTone.PROFESSIONAL,
            sentence=sentence,
        )
    )


def _metadata(response: ToolResponse) -> dict[str, object]:
    return {
        "provider": response.provider,
        "model": response.model,
        "usage": UsageModel(
            prompt_tokens=response.usage.prompt_tokens,
            completion_tokens=response.usage.completion_tokens,
            total_tokens=response.usage.total_tokens,
            requests=response.usage.requests,
        ),
        "warnings": list(response.warnings),
    }


def _to_comparison_response(result: ComparisonResult) -> CompareResponse:
    return CompareResponse(
        original=result.original,
        revised=result.revised,
        segments=[
            ComparisonSegmentModel(type=segment.type, text=segment.text, meaningful=segment.meaningful)
            for segment in result.segments
        ],
        added=result.added,
        removed=result.removed,
        has_changes=result.has_changes,
    )
