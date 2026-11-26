from io import BytesIO

from docx import Document

from paraphrase_me.domain.documents.errors import ExportError
from paraphrase_me.domain.documents.models import ParsedDocument, ProcessedDocument


def export_docx(document: ParsedDocument | ProcessedDocument) -> bytes:
    try:
        output = Document()
        for block in document.blocks:
            try:
                paragraph = output.add_paragraph(style=block.style or "Normal")
            except KeyError:
                paragraph = output.add_paragraph()
            run = paragraph.add_run(block.text)
            if block.bold:
                run.bold = True
            if block.italic:
                run.italic = True
            if block.underline:
                run.underline = True

        buffer = BytesIO()
        output.save(buffer)
        return buffer.getvalue()
    except Exception as exc:
        raise ExportError("The document could not be exported.") from exc
