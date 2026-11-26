from typing import Protocol

from .models import DocumentFormat, ParsedDocument, ProcessedDocument


class DocumentParser(Protocol):
    format: DocumentFormat

    def parse(self, data: bytes, filename: str) -> ParsedDocument: ...


class DocumentExporter(Protocol):
    format: DocumentFormat

    def export(self, document: ParsedDocument | ProcessedDocument) -> bytes: ...
