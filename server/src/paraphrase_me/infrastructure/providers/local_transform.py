import re

from paraphrase_me.domain.paraphrasing.models import (
    ParaphraseMode,
    ParaphraseRequest,
    ProviderRequest,
    ProviderResponse,
    RewriteStrength,
    Usage,
)

_SIMPLE_MAP: dict[str, str] = {
    "approximately": "about",
    "commence": "begin",
    "commenced": "began",
    "demonstrate": "show",
    "demonstrates": "shows",
    "due to the fact that": "because",
    "in order to": "to",
    "initially": "at first",
    "numerous": "many",
    "subsequently": "then",
    "terminate": "end",
    "utilize": "use",
    "utilizes": "uses",
    "utilized": "used",
    "very": "",
}

_FORMAL_MAP: dict[str, str] = {
    "about": "approximately",
    "begin": "commence",
    "help": "assist",
    "many": "numerous",
    "show": "demonstrate",
    "shows": "demonstrates",
    "then": "subsequently",
    "use": "utilize",
    "uses": "utilizes",
}

_FILLER_MAP: dict[str, str] = {
    "due to the fact that": "because",
    "in order to": "to",
    "at this point in time": "now",
    "very": "",
    "really": "",
}

_PREFIXES: dict[ParaphraseMode, str] = {
    ParaphraseMode.STANDARD: "In other words, ",
    ParaphraseMode.ACADEMIC: "Stated concisely, ",
    ParaphraseMode.SIMPLE: "Put simply, ",
    ParaphraseMode.FORMAL: "In concise terms, ",
    ParaphraseMode.FLUENT: "To put it smoothly, ",
    ParaphraseMode.SHORTER: "Briefly, ",
    ParaphraseMode.EXPANDED: "To clarify, ",
    ParaphraseMode.CREATIVE: "Put another way, ",
}

_VOCAB_SIMPLE_MAP: dict[str, str] = {
    "approximately": "about",
    "commence": "begin",
    "commenced": "began",
    "demonstrate": "show",
    "demonstrates": "shows",
    "due to the fact that": "because",
    "in order to": "to",
    "numerous": "many",
    "subsequently": "then",
    "terminate": "end",
    "utilize": "use",
    "utilizes": "uses",
    "utilized": "used",
}

_VOCAB_FORMAL_MAP: dict[str, str] = {
    "about": "approximately",
    "begin": "commence",
    "help": "assist",
    "many": "numerous",
    "show": "demonstrate",
    "shows": "demonstrates",
    "then": "subsequently",
    "use": "utilize",
    "uses": "utilizes",
}

_TONE_PREFIXES: dict[str, str] = {
    "formal": "Stated formally, ",
    "academic": "In academic terms, ",
    "professional": "In professional terms, ",
    "simple": "Put simply, ",
    "conversational": "In everyday terms, ",
}

_GRAMMAR_RULES: tuple[tuple[re.Pattern[str], str, str], ...] = (
    (re.compile(r"\bteh\b", re.IGNORECASE), "the", "Corrected a spelling mistake."),
    (re.compile(r"\brecieve\b", re.IGNORECASE), "receive", "Corrected a spelling mistake."),
    (re.compile(r"\brecieved\b|\brecvieved\b", re.IGNORECASE), "received", "Corrected a spelling mistake."),
    (re.compile(r"\bdefinately\b", re.IGNORECASE), "definitely", "Corrected a spelling mistake."),
    (re.compile(r"\bseperate\b", re.IGNORECASE), "separate", "Corrected a spelling mistake."),
    (re.compile(r"\boccured\b", re.IGNORECASE), "occurred", "Corrected a spelling mistake."),
    (re.compile(r"\bwich\b", re.IGNORECASE), "which", "Corrected a spelling mistake."),
    (re.compile(r"\bthier\b", re.IGNORECASE), "their", "Corrected a spelling mistake."),
    (re.compile(r"\banalyszed\b", re.IGNORECASE), "analyzed", "Corrected a spelling mistake."),
    (re.compile(r"\balot\b", re.IGNORECASE), "a lot", "Corrected a spacing mistake."),
    (
        re.compile(r"\bcould of\b", re.IGNORECASE),
        "could have",
        "Used the correct verb form.",
    ),
    (
        re.compile(r"\btheir\r?\s+are\b", re.IGNORECASE),
        "there are",
        "Used the correct word for the sentence.",
    ),
)

_REPEATED_WORD = re.compile(r"\b(\w+)\s+\1\b", re.IGNORECASE)
_SENTENCE_START = re.compile(r"(?:^|(?<=[.!?])\s+)([a-z])")
_SENTENCE_SPLIT = re.compile(r"(?<=[.!?])\s+")


def _replace(text: str, mapping: dict[str, str], limit: int | None = None) -> tuple[str, int]:
    replacements = 0
    for phrase in sorted(mapping, key=len, reverse=True):
        target = mapping[phrase]
        pattern = re.compile(r"(?<!\w)" + re.escape(phrase) + r"(?!\w)", re.IGNORECASE)

        def substitute(match: re.Match[str]) -> str:
            nonlocal replacements
            replacements += 1
            value = target
            matched = match.group(0)
            if matched.isupper():
                return value.upper()
            if matched[:1].isupper():
                return value[:1].upper() + value[1:]
            return value

        text = pattern.sub(substitute, text)
        if limit is not None and replacements >= limit:
            break
    return re.sub(r"[ \t]{2,}", " ", text).strip(), replacements


def _estimate_tokens(text: str) -> int:
    return max(1, len(text) // 4)


def _match_case(matched: str, value: str) -> str:
    if matched.isupper():
        return value.upper()
    if matched[:1].isupper():
        return value[:1].upper() + value[1:]
    return value


def _tool_sentences(text: str) -> list[str]:
    cleaned = re.sub(r"\s+", " ", text).strip()
    return [part.strip() for part in _SENTENCE_SPLIT.split(cleaned) if part.strip()]


def _clip(text: str, limit: int) -> str:
    cleaned = re.sub(r"\s+", " ", text).strip()
    if len(cleaned) <= limit:
        return cleaned
    shortened = cleaned[:limit].rsplit(" ", 1)[0].rstrip(" ,;:")
    return f"{shortened}..."


def _block(name: str, value: str) -> str:
    return f"<<<{name}\n{value.strip()}\n{name}>>>"


def _grammar_output(source: str) -> str:
    text = source
    notes: list[tuple[str, str, str]] = []

    for pattern, replacement, reason in _GRAMMAR_RULES:
        match = pattern.search(text)
        if not match:
            continue
        original = match.group(0)
        text = pattern.sub(lambda found: _match_case(found.group(0), replacement), text)
        notes.append((original, replacement, reason))

    repeated = _REPEATED_WORD.search(text)
    if repeated:
        text = _REPEATED_WORD.sub(lambda found: found.group(1), text)
        notes.append((repeated.group(0), repeated.group(1), "Removed a repeated word."))

    capitalized = _SENTENCE_START.subn(
        lambda found: found.group(1).upper(), text
    )
    if capitalized[1]:
        text = capitalized[0]
        notes.append(
            ("lowercase sentence start", "capitalized sentence start", "Capitalized the start of a sentence.")
        )

    cleaned = re.sub(r"\s+([,.!?;:])", r"\1", text)
    cleaned = re.sub(r"[ \t]{2,}", " ", cleaned).strip()
    if cleaned != text:
        notes.append(("uneven spacing", "even spacing", "Removed unnecessary spacing."))
        text = cleaned

    blocks = [_block("CORRECTED", text)]
    blocks.extend(_block("ISSUE", " :: ".join(note)) for note in notes)
    return "\n".join(blocks)


def _summary_output(source: str, depth: str) -> str:
    text = re.sub(r"\s+", " ", source).strip()
    sentences = _tool_sentences(text)
    primary = sentences[0] if sentences else text
    short = _clip(primary, 200)
    detailed = _clip(" ".join(sentences[:3]) if sentences else text, 550)

    paragraphs = [
        re.sub(r"\s+", " ", part).strip()
        for part in re.split(r"\n\s*\n", source.strip())
        if part.strip()
    ]
    ideas: list[str] = []
    candidates = [primary]
    candidates.extend(
        _tool_sentences(part)[0] for part in paragraphs[1:3] if _tool_sentences(part)
    )
    candidates.extend(sentences[1:3])
    for candidate in candidates:
        item = _clip(candidate, 160)
        if item and item not in ideas:
            ideas.append(item)
        if len(ideas) == 4:
            break
    if not ideas:
        ideas.append(short)

    points: list[str] = []
    for sentence in sentences[:4]:
        item = _clip(sentence, 120)
        if item and item not in points:
            points.append(item)
    if not points:
        points.append(short)

    blocks = [_block("SHORT", short), _block("DETAILED", detailed)]
    blocks.extend(_block("IDEA", idea) for idea in ideas)
    blocks.extend(_block("POINT", point) for point in points)
    return "\n".join(blocks)


def _sentence_output(source: str, selected: str) -> str:
    text = re.sub(r"\s+", " ", source).strip()
    sentences = _tool_sentences(text)
    target = selected.strip()
    if not target or target not in text:
        target = sentences[0] if sentences else text

    simple, _ = _replace(target, _VOCAB_SIMPLE_MAP)
    formal, _ = _replace(target, _VOCAB_FORMAL_MAP)
    lowered = target[:1].lower() + target[1:]
    candidates = (simple, formal, f"In other words, {lowered}", f"Put simply, {lowered}")

    options: list[str] = []
    for candidate in candidates:
        value = re.sub(r"\s+", " ", candidate).strip()
        if value and value not in options:
            options.append(value)
        if len(options) == 3:
            break
    return "\n".join(_block("OPTION", option) for option in options)


def _vocabulary_output(source: str, tone: str) -> str:
    text = re.sub(r"\s+", " ", source).strip()
    if tone in {"formal", "academic"}:
        mapping = _VOCAB_FORMAL_MAP
        reason = "Matches the selected tone."
    else:
        mapping = _VOCAB_SIMPLE_MAP
        reason = "Uses a clearer, less complicated word."

    notes: list[tuple[str, str, str]] = []
    for phrase in sorted(mapping, key=len, reverse=True):
        replacement = mapping[phrase]
        pattern = re.compile(r"(?<!\w)" + re.escape(phrase) + r"(?!\w)", re.IGNORECASE)
        if not pattern.search(text):
            continue
        text = pattern.sub(
            lambda found: _match_case(found.group(0), replacement), text
        )
        notes.append((phrase, replacement, reason))

    if tone in {"simple", "conversational"}:
        text, removed = _replace(text, _FILLER_MAP)
        if removed:
            notes.append(("filler wording", "direct wording", "Removed unnecessary filler."))

    text = re.sub(r"\s+([,.!?;:])", r"\1", text)
    text = re.sub(r"[ \t]{2,}", " ", text).strip()

    blocks = [_block("TEXT", text)]
    blocks.extend(_block("CHANGE", " :: ".join(note)) for note in notes)
    return "\n".join(blocks)


def _tone_output(source: str, tone: str) -> str:
    text = re.sub(r"\s+", " ", source).strip()
    if tone in {"formal", "academic"}:
        mapping = _VOCAB_FORMAL_MAP
    elif tone in {"simple", "conversational"}:
        mapping = _VOCAB_SIMPLE_MAP
    else:
        mapping = _FILLER_MAP

    text, _ = _replace(text, mapping)
    if tone in {"simple", "conversational"}:
        text, _ = _replace(text, _FILLER_MAP)
    if text == re.sub(r"\s+", " ", source).strip():
        prefix = _TONE_PREFIXES.get(tone, "In clear terms, ")
        text = prefix + text[:1].lower() + text[1:]
    return _block("TEXT", text)


def _writing_tool_output(request: ProviderRequest) -> str:
    source = request.source_text.strip()
    tool = request.metadata.get("tool", "")
    if tool == "grammar":
        return _grammar_output(source)
    if tool == "summarization":
        return _summary_output(source, request.metadata.get("depth", "short"))
    if tool == "sentence_rewriting":
        return _sentence_output(source, request.metadata.get("sentence", ""))
    if tool == "vocabulary":
        return _vocabulary_output(source, request.metadata.get("tone", "professional"))
    return _tone_output(source, request.metadata.get("tone", "professional"))


class LocalTransformProvider:
    name = "local_transform"

    async def generate(self, request: ProviderRequest) -> ProviderResponse:
        if request.task == "writing_tool":
            tool_text = _writing_tool_output(request)
            tool_prompt_tokens = _estimate_tokens(request.system_prompt + request.user_prompt)
            tool_completion_tokens = _estimate_tokens(tool_text)
            return ProviderResponse(
                text=tool_text,
                usage=Usage(
                    prompt_tokens=tool_prompt_tokens,
                    completion_tokens=tool_completion_tokens,
                    total_tokens=tool_prompt_tokens + tool_completion_tokens,
                ),
                model="local-rules-v1",
            )

        source = re.sub(r"\s+", " ", request.source_text).strip()
        text = source

        if request.mode in {ParaphraseMode.SIMPLE, ParaphraseMode.FLUENT}:
            limit = 2 if request.strength is RewriteStrength.LIGHT else None
            text, _ = _replace(text, _SIMPLE_MAP, limit)
        elif request.mode in {ParaphraseMode.ACADEMIC, ParaphraseMode.FORMAL}:
            limit = 2 if request.strength is RewriteStrength.LIGHT else None
            text, _ = _replace(text, _FORMAL_MAP, limit)
        elif request.mode is ParaphraseMode.SHORTER:
            text, _ = _replace(text, _FILLER_MAP)

        text = re.sub(r"\s+([,.!?;:])", r"\1", text).strip()
        if text == source:
            prefix = _PREFIXES[request.mode]
            text = prefix + text[:1].lower() + text[1:]

        completion_tokens = _estimate_tokens(text)
        prompt_tokens = _estimate_tokens(request.system_prompt + request.user_prompt)
        return ProviderResponse(
            text=text,
            usage=Usage(
                prompt_tokens=prompt_tokens,
                completion_tokens=completion_tokens,
                total_tokens=prompt_tokens + completion_tokens,
            ),
            model="local-rules-v1",
        )
