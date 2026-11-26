import re

from paraphrase_me.domain.writing_tools.errors import ToolOutputError
from paraphrase_me.domain.writing_tools.models import (
    GrammarIssue,
    GrammarResult,
    SentenceRewriteResult,
    SummaryResult,
    ToneResult,
    ToolRequest,
    ToolResult,
    VocabularyResult,
    VocabularySuggestion,
    WritingTool,
)

_BLOCK_TEMPLATE = r"<<<\s*{name}\s*\n(?P<body>.*?)\n\s*{name}\s*>>>"
_BULLET_PATTERN = re.compile(r"^\s*(?:[-*•]|\d+[.)])\s*")
_SENTENCE_SPLIT = re.compile(r"(?<=[.!?])\s+")


def split_sentences(text: str) -> tuple[str, ...]:
    cleaned = re.sub(r"\s+", " ", text).strip()
    if not cleaned:
        return ()
    return tuple(part.strip() for part in _SENTENCE_SPLIT.split(cleaned) if part.strip())


def _blocks(raw: str, name: str) -> tuple[str, ...]:
    pattern = re.compile(_BLOCK_TEMPLATE.format(name=name), re.DOTALL | re.IGNORECASE)
    return tuple(match.group("body").strip() for match in pattern.finditer(raw))


def _single(raw: str, name: str) -> str | None:
    values = _blocks(raw, name)
    return values[0] if values else None


def _clean_item(value: str) -> str:
    text = _BULLET_PATTERN.sub("", value.strip()).strip()
    if len(text) >= 2 and text[0] == text[-1] and text[0] in {'"', "'"}:
        text = text[1:-1].strip()
    return text


def _items(raw: str, name: str) -> tuple[str, ...]:
    values: list[str] = []
    for block in _blocks(raw, name):
        item = _clean_item(block.replace("\n", " "))
        if item and item not in values:
            values.append(item)
    return tuple(values)


def _fields(block: str) -> tuple[str, ...]:
    return tuple(part.strip() for part in block.split("::"))


def _require(value: str | None, label: str) -> str:
    if value is None or not value.strip():
        raise ToolOutputError(f"The result was missing a {label} section.")
    return value.strip()


def _parse_grammar(raw: str) -> GrammarResult:
    corrected = _require(_single(raw, "CORRECTED"), "corrected text")
    issues: list[GrammarIssue] = []
    for block in _blocks(raw, "ISSUE"):
        parts = _fields(block)
        if len(parts) < 2 or not parts[0] or not parts[1]:
            raise ToolOutputError("The result contained an unreadable grammar note.")
        explanation = parts[2] if len(parts) > 2 and parts[2] else "Review this wording for grammar."
        issues.append(GrammarIssue(parts[0], parts[1], explanation))
    return GrammarResult(corrected_text=corrected, issues=tuple(issues))


def _parse_summary(raw: str) -> SummaryResult:
    short = _require(_single(raw, "SHORT"), "short summary")
    detailed = _require(_single(raw, "DETAILED"), "detailed summary")
    ideas = _items(raw, "IDEA")
    points = _items(raw, "POINT")
    if not ideas:
        raise ToolOutputError("The result was missing main ideas.")
    if not points:
        raise ToolOutputError("The result was missing key points.")
    return SummaryResult(short, detailed, ideas, points)


def _parse_sentences(request: ToolRequest, raw: str) -> SentenceRewriteResult:
    source_sentences = split_sentences(request.text)
    selected = request.sentence.strip()
    if not selected or selected not in request.text:
        selected = source_sentences[0] if source_sentences else request.text.strip()

    alternatives: list[str] = []
    for block in _blocks(raw, "OPTION"):
        option = re.sub(r"\s+", " ", block).strip()
        if option and option not in alternatives:
            alternatives.append(option)
    if len(alternatives) < 2:
        raise ToolOutputError("The result did not include enough alternative sentences.")
    return SentenceRewriteResult(selected, request.text.strip(), tuple(alternatives[:3]))


def _parse_vocabulary(raw: str) -> VocabularyResult:
    text = _require(_single(raw, "TEXT"), "revised text")
    suggestions: list[VocabularySuggestion] = []
    for block in _blocks(raw, "CHANGE"):
        parts = _fields(block)
        if len(parts) < 2 or not parts[0] or not parts[1]:
            raise ToolOutputError("The result contained an unreadable vocabulary note.")
        reason = parts[2] if len(parts) > 2 and parts[2] else "Chosen to suit the selected tone."
        suggestions.append(VocabularySuggestion(parts[0], parts[1], reason))
    return VocabularyResult(text, tuple(suggestions))


def parse_tool_output(request: ToolRequest, raw: str) -> ToolResult:
    if request.tool is WritingTool.GRAMMAR:
        return _parse_grammar(raw)
    if request.tool is WritingTool.SUMMARIZATION:
        return _parse_summary(raw)
    if request.tool is WritingTool.SENTENCE_REWRITING:
        return _parse_sentences(request, raw)
    if request.tool is WritingTool.VOCABULARY:
        return _parse_vocabulary(raw)
    return ToneResult(_require(_single(raw, "TEXT"), "revised text"), request.tone)
