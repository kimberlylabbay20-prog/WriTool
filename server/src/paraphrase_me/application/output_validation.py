import re
from dataclasses import dataclass

from paraphrase_me.domain.paraphrasing.errors import OutputValidationError

_CITATION_PATTERN = re.compile(
    r"\[\d+\]|\bet al\.?\b|\bsource:\b|\baccording to \[|\bhttps?://|\bdoi:\b",
    re.IGNORECASE,
)
_NUMBER_PATTERN = re.compile(r"(?<!\w)\d+(?:[.,]\d+)*(?:%|°)?(?!\w)")
_ACRONYM_PATTERN = re.compile(r"(?<![A-Za-z])[A-Z]{2,}(?![A-Za-z])")
_TITLE_WORD_PATTERN = re.compile(r"\b[A-Z][a-z]{2,}\b")
_WORD_PATTERN = re.compile(r"[^\W_]+(?:['’-][^\W_]+)*", re.UNICODE)
_SENTENCE_SPLIT = re.compile(r"(?<=[.!?])\s+")
_MALFORMED_PATTERNS = (
    re.compile(r"<<<\s*(PASSAGE|CONTEXT)", re.IGNORECASE),
    re.compile(r"(PASSAGE|CONTEXT)\s*>>>", re.IGNORECASE),
    re.compile(r"<\s*think\s*>", re.IGNORECASE),
    re.compile(r"\b(?:rewritten text|output|result|answer)\s*:", re.IGNORECASE),
    re.compile(r"^\s*(?:here is|here's|sure|certainly)\b", re.IGNORECASE),
    re.compile(r"\bas an ai\b", re.IGNORECASE),
)
_STOPWORDS = frozenset(
    """
    a an and are as at be by for from has have in is it of on or that the their this to
    was were will with you your but if not i me my we our he she they them its
    """.split()
)
_CONCEPT_FAMILIES = {
    "student": "person",
    "students": "person",
    "learner": "person",
    "learners": "person",
    "use": "use",
    "uses": "use",
    "used": "use",
    "utilize": "use",
    "utilizes": "use",
    "utilized": "use",
    "employ": "use",
    "employs": "use",
    "employed": "use",
    "online": "online",
    "digital": "online",
    "web": "online",
    "tool": "tool",
    "tools": "tool",
    "resource": "tool",
    "resources": "tool",
    "check": "check",
    "checks": "check",
    "checked": "check",
    "spot": "check",
    "spots": "check",
    "detect": "check",
    "detects": "check",
    "find": "check",
    "finds": "check",
    "found": "check",
    "writing": "writing",
    "written": "writing",
    "error": "error",
    "errors": "error",
    "mistake": "error",
    "mistakes": "error",
    "improve": "improve",
    "improves": "improve",
    "improved": "improve",
    "enhance": "improve",
    "enhances": "improve",
    "enhanced": "improve",
    "clarity": "clarity",
    "clear": "clarity",
    "clearer": "clarity",
    "clearly": "clarity",
    "help": "help",
    "helps": "help",
    "helped": "help",
    "assist": "help",
    "assists": "help",
    "aid": "help",
    "aids": "help",
    "many": "many",
    "numerous": "many",
    "these": "these",
    "those": "these",
}


@dataclass(frozen=True)
class OutputCheck:
    reason: str | None = None
    warnings: tuple[str, ...] = ()

    @property
    def is_valid(self) -> bool:
        return self.reason is None


def _normalize(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def _starts_sentence(text: str, index: int) -> bool:
    position = index - 1
    while position >= 0 and text[position].isspace():
        position -= 1
    return position < 0 or text[position] in ".!?;\n"


def _protected_tokens(original: str) -> set[str]:
    tokens = set(_NUMBER_PATTERN.findall(original))
    tokens.update(_ACRONYM_PATTERN.findall(original))
    for match in _TITLE_WORD_PATTERN.finditer(original):
        if not _starts_sentence(original, match.start()):
            tokens.add(match.group(0))
    return tokens


def _tokens(text: str) -> list[str]:
    return [token.lower() for token in _WORD_PATTERN.findall(text)]


def _stem(token: str) -> str:
    if len(token) > 4 and token.endswith("ies"):
        return f"{token[:-3]}y"
    if len(token) > 4 and token.endswith("ing"):
        return token[:-3]
    if len(token) > 4 and token.endswith("ed"):
        return token[:-2]
    if len(token) > 4 and token.endswith("ly"):
        return token[:-2]
    if len(token) > 3 and token.endswith("es"):
        return token[:-2]
    if len(token) > 3 and token.endswith("s") and not token.endswith("ss"):
        return token[:-1]
    return token


def _concept_key(token: str) -> str:
    if token in _CONCEPT_FAMILIES:
        return _CONCEPT_FAMILIES[token]
    stemmed = _stem(token)
    return _CONCEPT_FAMILIES.get(stemmed, stemmed)


def _content_tokens(text: str) -> set[str]:
    return {
        _concept_key(token)
        for token in _tokens(text)
        if token not in _STOPWORDS and (len(token) > 2 or token.isdigit())
    }


def _sentence_count(text: str) -> int:
    return sum(
        1
        for sentence in _SENTENCE_SPLIT.split(text)
        if len(_tokens(sentence)) >= 4
    )


def _is_wrapper_copy(candidate: str, source: str) -> bool:
    index = candidate.lower().find(source.lower())
    if index < 0:
        return False
    prefix = candidate[:index].strip()
    suffix = candidate[index + len(source):].strip()
    return len(_tokens(prefix)) <= 8 and len(_tokens(suffix)) <= 8


def _is_insignificant_rewrite(candidate: str, source: str) -> bool:
    source_tokens = _tokens(source)
    candidate_tokens = _tokens(candidate)
    if not source_tokens or len(source_tokens) != len(candidate_tokens):
        return False
    changed = sum(
        1 for source_token, candidate_token in zip(source_tokens, candidate_tokens)
        if source_token != candidate_token
    )
    allowed = max(2, int(len(source_tokens) * 0.1))
    return changed <= allowed


def _has_malformed_metadata(candidate: str, source: str) -> bool:
    if (candidate.startswith("```") or candidate.endswith("```")) and "```" not in source:
        return True
    for pattern in _MALFORMED_PATTERNS:
        if pattern.search(candidate) and not pattern.search(source):
            return True
    return False


def validate_output(candidate: str, original: str) -> OutputCheck:
    cleaned = _normalize(candidate)
    source = _normalize(original)

    if not cleaned:
        return OutputCheck(reason="The result was empty. Rewrite the passage again.")
    if _has_malformed_metadata(cleaned, source):
        return OutputCheck(reason="The result contained labels or formatting instead of only the rewritten passage.")

    source_length = len(source)
    result_length = len(cleaned)
    if result_length < max(16, int(source_length * 0.35)):
        return OutputCheck(reason="The result was too short. Keep the original details.")
    if result_length > int(source_length * 2.5) + 120:
        return OutputCheck(reason="The result was too long. Keep the rewrite close to the source.")

    if cleaned == source:
        return OutputCheck(reason="The result was unchanged. Rewrite the passage more freely.")
    if _is_wrapper_copy(cleaned, source):
        return OutputCheck(reason="The result only added words around the original. Rewrite the passage more freely.")
    if _is_insignificant_rewrite(cleaned, source):
        return OutputCheck(reason="The result only changed a few words. Restructure the sentences instead.")

    source_content = _content_tokens(source)
    candidate_content = _content_tokens(cleaned)
    retained_ratio = 1.0
    if len(source_content) >= 8:
        retained_ratio = len(source_content & candidate_content) / len(source_content)
        if retained_ratio < 0.45:
            return OutputCheck(reason="The result omitted substantial details from the source.")

    source_sentences = _sentence_count(source)
    candidate_sentences = _sentence_count(cleaned)
    if (
        source_sentences >= 3
        and candidate_sentences < max(1, source_sentences // 2)
        and result_length < source_length * 0.7
    ):
        return OutputCheck(reason="The result omitted substantial portions of the source.")

    missing = [token for token in _protected_tokens(source) if token not in cleaned]
    if missing:
        return OutputCheck(reason="The result dropped important names, dates, numbers, or terms.")

    original_citations = set(_CITATION_PATTERN.findall(source))
    new_citations = set(_CITATION_PATTERN.findall(cleaned)) - original_citations
    if new_citations:
        return OutputCheck(reason="The result introduced citation-like text that was not in the source.")

    warnings: list[str] = []
    if source_length and result_length < source_length * 0.6:
        warnings.append("The result is much shorter than the source; review it carefully.")
    if source_length and result_length > source_length * 1.7:
        warnings.append("The result is much longer than the source; review it carefully.")
    if retained_ratio < 0.65:
        warnings.append("The result may have omitted some details; review it carefully.")

    return OutputCheck(warnings=tuple(warnings))


def find_protected_tokens(original: str) -> set[str]:
    return _protected_tokens(_normalize(original))


def require_valid_output(candidate: str, original: str) -> OutputCheck:
    check = validate_output(candidate, original)
    if not check.is_valid:
        raise OutputValidationError(check.reason or "The result could not be verified.")
    return check
