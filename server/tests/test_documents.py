import asyncio
from io import BytesIO

import pytest
from docx import Document

from paraphrase_me.application.document_chunker import chunk_document
from paraphrase_me.application.document_service import DocumentService
from paraphrase_me.domain.documents.errors import (
    EmptyDocumentError,
    FileTooLargeError,
    InvalidDocumentError,
    UnsupportedFormatError,
)
from paraphrase_me.domain.documents.models import (
    DocumentBlock,
    DocumentFormat,
    ParsedDocument,
)
from paraphrase_me.domain.paraphrasing.models import ParaphraseMode, RewriteStrength
from paraphrase_me.infrastructure.documents import get_exporter, get_parser


def make_docx(specs: list[tuple[str, str, bool, bool, bool]]) -> bytes:
    document = Document()
    for text, style, bold, italic, underline in specs:
        paragraph = document.add_paragraph(style=style)
        run = paragraph.add_run(text)
        run.bold = bold
        run.italic = italic
        run.underline = underline
    buffer = BytesIO()
    document.save(buffer)
    return buffer.getvalue()


def test_short_docx_preserves_order_and_basic_formatting() -> None:
    data = make_docx(
        [
            ("Notes on 2024", "Heading 1", False, False, False),
            ("Students utilize 20 sources.", "Normal", True, False, False),
            ("Results were clear: 35% faster.", "Normal", False, True, True),
        ]
    )

    parsed = get_parser(DocumentFormat.DOCX).parse(data, "notes.docx")

    assert [block.text for block in parsed.blocks] == [
        "Notes on 2024",
        "Students utilize 20 sources.",
        "Results were clear: 35% faster.",
    ]
    assert parsed.blocks[0].is_heading
    assert parsed.blocks[1].bold
    assert parsed.blocks[2].italic
    assert parsed.blocks[2].underline
    assert parsed.blocks[2].text == "Results were clear: 35% faster."


def test_txt_preserves_paragraphs_special_characters_and_headings() -> None:
    text = "# Étude 2024\r\n\r\nCafé — naïve ✓ 35%.\r\n\r\nSecond paragraph: α + β = γ."

    parsed = get_parser(DocumentFormat.TXT).parse(text.encode("utf-8"), "notes.txt")

    assert [block.text for block in parsed.blocks] == [
        "Étude 2024",
        "Café — naïve ✓ 35%.",
        "Second paragraph: α + β = γ.",
    ]
    assert parsed.blocks[0].is_heading
    assert parsed.blocks[0].style == "Heading 1"


def test_empty_files_are_rejected() -> None:
    with pytest.raises(EmptyDocumentError):
        get_parser(DocumentFormat.TXT).parse(b"", "empty.txt")

    empty_docx = make_docx([])
    with pytest.raises(EmptyDocumentError):
        get_parser(DocumentFormat.DOCX).parse(empty_docx, "empty.docx")


def test_malformed_docx_is_rejected_safely() -> None:
    with pytest.raises(InvalidDocumentError) as error:
        get_parser(DocumentFormat.DOCX).parse(b"not a zip file", "broken.docx")

    assert "malformed" in error.value.message.lower()


def test_pdf_and_unknown_extensions_are_rejected() -> None:
    service = DocumentService(lambda *args: asyncio.sleep(0))

    with pytest.raises(UnsupportedFormatError) as pdf_error:
        service.import_document(b"%PDF-1.7 fake", "paper.pdf")
    assert "planned" in pdf_error.value.message.lower()

    with pytest.raises(UnsupportedFormatError):
        service.import_document(b"data", "notes.rtf")


def test_oversized_files_are_rejected() -> None:
    service = DocumentService(lambda *args: asyncio.sleep(0), max_bytes=32)

    with pytest.raises(FileTooLargeError):
        service.import_document(b"x" * 64, "large.txt")


def test_long_docx_chunks_keep_order_context_and_sentences() -> None:
    specs: list[tuple[str, str, bool, bool, bool]] = []
    for index in range(40):
        specs.append(
            (
                f"Section {index}. First sentence has {index} facts. Second sentence ends here.",
                "Normal",
                False,
                False,
                False,
            )
        )
    parsed = get_parser(DocumentFormat.DOCX).parse(make_docx(specs), "long.docx")

    chunks = chunk_document(parsed, target_chars=300, max_chars=600)

    assert len(chunks) > 1
    assert [block.text for chunk in chunks for block in chunk.blocks] == [
        block.text for block in parsed.blocks
    ]
    assert all(chunk.context for chunk in chunks[1:])
    assert all(block.text.endswith(".") for chunk in chunks for block in chunk.blocks)


def test_process_document_keeps_failed_chunks_without_corruption() -> None:
    specs = [
        ("Heading", "Heading 1", False, False, False),
        ("First paragraph with 12 items.", "Normal", False, False, False),
        ("Second paragraph with 2024 data.", "Normal", True, False, False),
    ]
    data = make_docx(specs)
    calls = 0

    async def rewrite(text: str, context: str, mode, strength) -> str:
        nonlocal calls
        calls += 1
        if calls == 2:
            raise RuntimeError("temporary failure")
        return f"{text} Revised."

    service = DocumentService(rewrite)

    processed = asyncio.run(
        service.process_document(
            data,
            "report.docx",
            mode=ParaphraseMode.ACADEMIC,
            strength=RewriteStrength.LIGHT,
        )
    )

    assert processed.blocks[0].text == "Heading"
    assert processed.blocks[1].text.endswith("Revised.")
    assert processed.blocks[2].text == "Second paragraph with 2024 data."
    assert processed.failed_chunks == (0,)
    assert any("original text" in warning for warning in processed.warnings)


def test_docx_export_preserves_styles_and_flags() -> None:
    source = ParsedDocument(
        filename="format.docx",
        format=DocumentFormat.DOCX,
        blocks=(
            DocumentBlock(text="Title", kind="heading", style="Heading 1"),
            DocumentBlock(text="Important 2024 facts.", bold=True, italic=True),
        ),
    )

    data = get_exporter(DocumentFormat.DOCX).export(source)
    reopened = Document(BytesIO(data))

    assert reopened.paragraphs[0].text == "Title"
    assert reopened.paragraphs[0].style.name.startswith("Heading")
    assert reopened.paragraphs[1].runs[0].bold is True
    assert reopened.paragraphs[1].runs[0].italic is True


def test_txt_export_round_trips_headings() -> None:
    source = ParsedDocument(
        filename="notes.txt",
        format=DocumentFormat.TXT,
        blocks=(
            DocumentBlock(text="Overview", kind="heading", style="Heading 1"),
            DocumentBlock(text="Line one — ✓"),
        ),
    )

    data = get_exporter(DocumentFormat.TXT).export(source)
    parsed = get_parser(DocumentFormat.TXT).parse(data, "notes.txt")

    assert [block.text for block in parsed.blocks] == ["Overview", "Line one — ✓"]
    assert parsed.blocks[0].is_heading
