from collections.abc import Awaitable, Callable
from dataclasses import replace
from pathlib import Path

from paraphrase_me.domain.documents.errors import (
    EmptyDocumentError,
    FileTooLargeError,
    UnsupportedFormatError,
)
from paraphrase_me.domain.documents.models import (
    SUPPORTED_EXPORT_FORMATS,
    SUPPORTED_IMPORT_FORMATS,
    DocumentBlock,
    DocumentFormat,
    ParsedDocument,
    ProcessedDocument,
)
from paraphrase_me.domain.paraphrasing.models import ParaphraseMode, RewriteStrength
from paraphrase_me.infrastructure.documents import detect_format, get_exporter, get_parser

from .document_chunker import chunk_document

RewriteCallback = Callable[[str, str, ParaphraseMode, RewriteStrength], Awaitable[str]]


class DocumentService:
    def __init__(
        self,
        rewrite: RewriteCallback,
        *,
        max_bytes: int = 10 * 1024 * 1024,
        chunk_target_chars: int = 2500,
        chunk_max_chars: int = 4000,
    ) -> None:
        self.rewrite = rewrite
        self.max_bytes = max_bytes
        self.chunk_target_chars = chunk_target_chars
        self.chunk_max_chars = chunk_max_chars

    def import_document(self, data: bytes, filename: str) -> ParsedDocument:
        format = detect_format(filename)
        if format not in SUPPORTED_IMPORT_FORMATS:
            raise UnsupportedFormatError(
                "PDF import is planned but not available yet. Use TXT or DOCX."
            )
        if len(data) > self.max_bytes:
            raise FileTooLargeError(
                f"Files must be {self.max_bytes // (1024 * 1024)} MB or smaller."
            )
        if not data:
            raise EmptyDocumentError("The selected file is empty.")

        safe_name = Path(filename).name
        return get_parser(format).parse(data, safe_name)

    async def process_document(
        self,
        data: bytes,
        filename: str,
        *,
        mode: ParaphraseMode,
        strength: RewriteStrength,
    ) -> ProcessedDocument:
        parsed = self.import_document(data, filename)
        chunks = chunk_document(
            parsed,
            target_chars=self.chunk_target_chars,
            max_chars=self.chunk_max_chars,
        )

        blocks: list[DocumentBlock] = []
        warnings: list[str] = list(parsed.warnings)
        failed_chunks: set[int] = set()

        for chunk in chunks:
            for block in chunk.blocks:
                if block.is_heading or not block.text.strip():
                    blocks.append(block)
                    continue
                try:
                    rewritten = await self.rewrite(block.text, chunk.context, mode, strength)
                    cleaned = rewritten.strip()
                    if not cleaned:
                        raise ValueError("empty rewrite")
                    blocks.append(replace(block, text=cleaned))
                except Exception:
                    failed_chunks.add(chunk.index)
                    blocks.append(block)

        for index in sorted(failed_chunks):
            warnings.append(
                f"Section {index + 1} kept its original text because it could not be processed."
            )

        return ProcessedDocument(
            filename=parsed.filename,
            format=parsed.format,
            blocks=tuple(blocks),
            warnings=tuple(warnings),
            failed_chunks=tuple(sorted(failed_chunks)),
        )

    def export_document(self, document: ParsedDocument | ProcessedDocument, format: DocumentFormat) -> bytes:
        if format not in SUPPORTED_EXPORT_FORMATS:
            raise UnsupportedFormatError(
                "PDF export is planned but not available yet. Use TXT or DOCX."
            )
        return get_exporter(format).export(document)
