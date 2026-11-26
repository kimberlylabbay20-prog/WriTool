from dataclasses import dataclass
from enum import Enum

from paraphrase_me.domain.paraphrasing.models import Usage


class WritingTool(str, Enum):
    GRAMMAR = "grammar"
    SUMMARIZATION = "summarization"
    SENTENCE_REWRITING = "sentence_rewriting"
    VOCABULARY = "vocabulary"
    TONE = "tone"


class SummaryDepth(str, Enum):
    SHORT = "short"
    DETAILED = "detailed"


class WritingTone(str, Enum):
    FORMAL = "formal"
    ACADEMIC = "academic"
    PROFESSIONAL = "professional"
    SIMPLE = "simple"
    CONVERSATIONAL = "conversational"


@dataclass(frozen=True)
class ToolRequest:
    text: str
    tool: WritingTool
    depth: SummaryDepth = SummaryDepth.SHORT
    tone: WritingTone = WritingTone.PROFESSIONAL
    sentence: str = ""


@dataclass(frozen=True)
class GrammarIssue:
    original: str
    suggestion: str
    explanation: str


@dataclass(frozen=True)
class GrammarResult:
    corrected_text: str
    issues: tuple[GrammarIssue, ...]


@dataclass(frozen=True)
class SummaryResult:
    short: str
    detailed: str
    main_ideas: tuple[str, ...]
    key_points: tuple[str, ...]


@dataclass(frozen=True)
class SentenceRewriteResult:
    sentence: str
    passage: str
    alternatives: tuple[str, ...]


@dataclass(frozen=True)
class VocabularySuggestion:
    original: str
    suggestion: str
    reason: str


@dataclass(frozen=True)
class VocabularyResult:
    text: str
    suggestions: tuple[VocabularySuggestion, ...]


@dataclass(frozen=True)
class ToneResult:
    text: str
    tone: WritingTone


ToolResult = GrammarResult | SummaryResult | SentenceRewriteResult | VocabularyResult | ToneResult


@dataclass(frozen=True)
class ToolResponse:
    tool: WritingTool
    result: ToolResult
    provider: str
    model: str | None
    usage: Usage
    warnings: tuple[str, ...] = ()


@dataclass(frozen=True)
class ComparisonSegment:
    type: str
    text: str
    meaningful: bool = False


@dataclass(frozen=True)
class ComparisonResult:
    original: str
    revised: str
    segments: tuple[ComparisonSegment, ...]
    added: int
    removed: int

    @property
    def has_changes(self) -> bool:
        return self.added > 0 or self.removed > 0
