import re
from difflib import SequenceMatcher

from paraphrase_me.domain.writing_tools.models import ComparisonResult, ComparisonSegment

_TOKEN_PATTERN = re.compile(r"\w+(?:['’-]\w+)*|[^\w\s]+|\s+")
_WORD_PATTERN = re.compile(r"\w")


def _tokens(text: str) -> list[str]:
    return _TOKEN_PATTERN.findall(text)


def _word_count(tokens: list[str]) -> int:
    return sum(1 for token in tokens if _WORD_PATTERN.search(token))


def _is_meaningful(tokens: list[str]) -> bool:
    return _word_count(tokens) > 0


def compare_texts(original: str, revised: str) -> ComparisonResult:
    source = original.strip()
    candidate = revised.strip()
    source_tokens = _tokens(source)
    revised_tokens = _tokens(candidate)
    matcher = SequenceMatcher(None, source_tokens, revised_tokens, autojunk=False)

    segments: list[ComparisonSegment] = []
    added = 0
    removed = 0

    def append(kind: str, tokens: list[str], is_meaningful: bool) -> None:
        text = "".join(tokens)
        if not text:
            return
        if segments and segments[-1].type == kind:
            previous = segments[-1]
            segments[-1] = ComparisonSegment(
                kind, previous.text + text, previous.meaningful or is_meaningful
            )
            return
        segments.append(ComparisonSegment(kind, text, is_meaningful))

    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag == "equal":
            append("same", source_tokens[i1:i2], False)
            continue
        removed_tokens = source_tokens[i1:i2]
        added_tokens = revised_tokens[j1:j2]
        if removed_tokens:
            removed += _word_count(removed_tokens)
            append("removed", removed_tokens, _is_meaningful(removed_tokens))
        if added_tokens:
            added += _word_count(added_tokens)
            append("added", added_tokens, _is_meaningful(added_tokens))

    return ComparisonResult(source, candidate, tuple(segments), added, removed)
