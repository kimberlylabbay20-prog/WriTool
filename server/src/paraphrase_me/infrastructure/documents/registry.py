from pathlib import Path

from paraphrase_me.domain.documents.errors import UnsupportedFormatError
from paraphrase_me.domain.documents.models import DocumentFormat
from paraphrase_me.domain.documents.ports import DocumentExporter, DocumentParser

from .docx_exporter import export_docx
from .docx_parser import DocxDocumentParser
from .pdf_planned import PlannedPdfExporter, PlannedPdfParser
from .txt_exporter import export_txt
from .txt_parser import TextDocumentParser


class _FunctionExporter:
    def __init__(self, format: DocumentFormat, function) -> None:
        self.format = format
        self._function = function

    def export(self, document) -> bytes:
        return self._function(document)


_PARSERS: dict[DocumentFormat, DocumentParser] = {
    DocumentFormat.TXT: TextDocumentParser(),
    DocumentFormat.DOCX: DocxDocumentParser(),
    DocumentFormat.PDF: PlannedPdfParser(),
}

_EXPORTERS: dict[DocumentFormat, DocumentExporter] = {
    DocumentFormat.TXT: _FunctionExporter(DocumentFormat.TXT, export_txt),
    DocumentFormat.DOCX: _FunctionExporter(DocumentFormat.DOCX, export_docx),
    DocumentFormat.PDF: PlannedPdfExporter(),
}


def detect_format(filename: str) -> DocumentFormat:
    suffix = Path(filename).suffix.lower().lstrip(".")
    try:
        return DocumentFormat(suffix)
    except ValueError as exc:
        raise UnsupportedFormatError(
            "Only TXT and DOCX files are supported. PDF import is planned but not available yet."
        ) from exc


def get_parser(format: DocumentFormat) -> DocumentParser:
    return _PARSERS[format]


def get_exporter(format: DocumentFormat) -> DocumentExporter:
    return _EXPORTERS[format]
