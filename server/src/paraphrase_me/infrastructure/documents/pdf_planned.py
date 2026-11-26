from paraphrase_me.domain.documents.errors import UnsupportedFormatError
from paraphrase_me.domain.documents.models import DocumentFormat, ParsedDocument, ProcessedDocument


class PlannedPdfParser:
    format = DocumentFormat.PDF

    def parse(self, data: bytes, filename: str) -> ParsedDocument:
        raise UnsupportedFormatError(
            "PDF import is planned but not available yet. Use TXT or DOCX."
        )


class PlannedPdfExporter:
    format = DocumentFormat.PDF

    def export(self, document: ParsedDocument | ProcessedDocument) -> bytes:
        raise UnsupportedFormatError(
            "PDF export is planned but not available yet. Use TXT or DOCX."
        )
