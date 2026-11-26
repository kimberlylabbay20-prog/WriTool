from io import BytesIO
from zipfile import BadZipFile, ZipFile

from docx import Document
from docx.oxml.ns import qn
from docx.table import Table
from docx.text.paragraph import Paragraph

from paraphrase_me.domain.documents.errors import EmptyDocumentError, InvalidDocumentError
from paraphrase_me.domain.documents.models import (
    DocumentBlock,
    DocumentFormat,
    ParsedDocument,
)


def _iter_items(document: Document):
    for child in document.element.body.iterchildren():
        if child.tag == qn("w:p"):
            yield Paragraph(child, document)
        elif child.tag == qn("w:tbl"):
            yield Table(child, document)


def _format_flags(paragraph: Paragraph) -> tuple[bool, bool, bool]:
    bold = any(run.bold is True for run in paragraph.runs)
    italic = any(run.italic is True for run in paragraph.runs)
    underline = any(run.underline is True for run in paragraph.runs)
    return bold, italic, underline


def _block_from_paragraph(
    paragraph: Paragraph,
    *,
    table_cell: bool = False,
) -> DocumentBlock | None:
    text = paragraph.text.strip()
    if not text:
        return None

    style = paragraph.style.name if paragraph.style else "Normal"
    lower_style = style.lower()
    is_heading = lower_style.startswith("heading") or "title" in lower_style
    if table_cell and not is_heading:
        style = "Table Cell"
    bold, italic, underline = _format_flags(paragraph)
    return DocumentBlock(
        text=text,
        kind="heading" if is_heading else "paragraph",
        style=style,
        bold=bold,
        italic=italic,
        underline=underline,
    )


class DocxDocumentParser:
    format = DocumentFormat.DOCX

    def __init__(
        self,
        *,
        max_uncompressed_bytes: int = 50 * 1024 * 1024,
        max_entries: int = 1000,
    ) -> None:
        self.max_uncompressed_bytes = max_uncompressed_bytes
        self.max_entries = max_entries

    def parse(self, data: bytes, filename: str) -> ParsedDocument:
        if not data.startswith(b"PK\x03\x04"):
            raise InvalidDocumentError("The DOCX file is malformed or encrypted.")

        try:
            with ZipFile(BytesIO(data)) as archive:
                entries = archive.infolist()
                if len(entries) > self.max_entries:
                    raise InvalidDocumentError("The DOCX file has too many entries.")
                if sum(entry.file_size for entry in entries) > self.max_uncompressed_bytes:
                    raise InvalidDocumentError("The DOCX file expands beyond the allowed size.")

            document = Document(BytesIO(data))
            blocks: list[DocumentBlock] = []
            warnings: list[str] = []
            has_tables = False

            for item in _iter_items(document):
                if isinstance(item, Table):
                    has_tables = True
                    for row in item.rows:
                        for cell in row.cells:
                            for paragraph in cell.paragraphs:
                                block = _block_from_paragraph(paragraph, table_cell=True)
                                if block is not None:
                                    blocks.append(block)
                    continue

                block = _block_from_paragraph(item)
                if block is not None:
                    blocks.append(block)

        except (BadZipFile, KeyError, ValueError, OSError, AttributeError) as exc:
            raise InvalidDocumentError("The DOCX file could not be read.") from exc

        if not blocks:
            raise EmptyDocumentError("The DOCX file has no readable paragraphs.")
        if has_tables:
            warnings.append("Table content was flattened into ordered paragraphs.")

        return ParsedDocument(
            filename=filename,
            format=self.format,
            blocks=tuple(blocks),
            warnings=tuple(warnings),
        )
