from io import BytesIO
from zipfile import ZIP_DEFLATED, ZipFile

import pytest

from paraphrase_me.domain.documents.errors import InvalidDocumentError
from paraphrase_me.infrastructure.documents.docx_parser import DocxDocumentParser


def test_docx_parser_rejects_excessive_uncompressed_size():
    buffer = BytesIO()
    with ZipFile(buffer, "w", ZIP_DEFLATED) as archive:
        archive.writestr("word/document.xml", b"x" * 4096)

    parser = DocxDocumentParser(max_uncompressed_bytes=1024)
    with pytest.raises(InvalidDocumentError, match="expands"):
        parser.parse(buffer.getvalue(), "sample.docx")
