import re
from dataclasses import replace

from paraphrase_me.domain.documents.models import (
    DocumentBlock,
    DocumentChunk,
    ParsedDocument,
)

_SENTENCE_BOUNDARY = re.compile(r"(?<=[.!?])\s+")
_MAX_CONTEXT_CHARS = 240


def split_sentences(text: str) -> list[str]:
    return [part.strip() for part in _SENTENCE_BOUNDARY.split(text) if part.strip()]


def _split_words(text: str, max_chars: int) -> list[str]:
    pieces: list[str] = []
    current: list[str] = []
    length = 0
    for word in text.split():
        extra = len(word) + (1 if current else 0)
        if current and length + extra > max_chars:
            pieces.append(" ".join(current))
            current = [word]
            length = len(word)
        else:
            current.append(word)
            length += extra
    if current:
        pieces.append(" ".join(current))
    return pieces


def _split_block(block: DocumentBlock, max_chars: int) -> list[DocumentBlock]:
    if block.is_heading or len(block.text) <= max_chars:
        return [block]

    pieces: list[str] = []
    current = ""
    for sentence in split_sentences(block.text):
        fragments = (
            _split_words(sentence, max_chars)
            if len(sentence) > max_chars
            else [sentence]
        )
        for fragment in fragments:
            candidate = f"{current} {fragment}".strip()
            if current and len(candidate) > max_chars:
                pieces.append(current)
                current = fragment
            else:
                current = candidate
    if current:
        pieces.append(current)

    return [replace(block, text=piece) for piece in pieces]


def _tail_sentence(text: str) -> str:
    sentences = split_sentences(text)
    if not sentences:
        return ""
    return sentences[-1][-_MAX_CONTEXT_CHARS:]


def chunk_document(
    document: ParsedDocument,
    *,
    target_chars: int = 2500,
    max_chars: int = 4000,
) -> tuple[DocumentChunk, ...]:
    chunks: list[DocumentChunk] = []
    current: list[DocumentBlock] = []
    current_length = 0
    context = ""

    def flush() -> None:
        nonlocal current, current_length, context
        if not current:
            return
        chunks.append(
            DocumentChunk(
                index=len(chunks),
                blocks=tuple(current),
                context=context,
            )
        )
        context = _tail_sentence("\n\n".join(block.text for block in current))
        current = []
        current_length = 0

    for block in document.blocks:
        for piece in _split_block(block, max_chars):
            if current and (piece.is_heading or current_length + len(piece.text) > target_chars):
                flush()
            current.append(piece)
            current_length += len(piece.text)

    flush()
    return tuple(chunks)
