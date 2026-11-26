from dataclasses import dataclass
from enum import Enum


class DocumentFormat(str, Enum):
    TXT = "txt"
    DOCX = "docx"
    PDF = "pdf"


SUPPORTED_IMPORT_FORMATS = (DocumentFormat.TXT, DocumentFormat.DOCX)
SUPPORTED_EXPORT_FORMATS = (DocumentFormat.TXT, DocumentFormat.DOCX)
PLANNED_FORMATS = (DocumentFormat.PDF,)


@dataclass(frozen=True)
class DocumentBlock:
    text: str
    kind: str = "paragraph"
    style: str = "Normal"
    bold: bool = False
    italic: bool = False
    underline: bool = False

    @property
    def is_heading(self) -> bool:
        return self.kind == "heading"


@dataclass(frozen=True)
class ParsedDocument:
    filename: str
    format: DocumentFormat
    blocks: tuple[DocumentBlock, ...]
    warnings: tuple[str, ...] = ()

    @property
    def plain_text(self) -> str:
        return "\n\n".join(block.text for block in self.blocks)


@dataclass(frozen=True)
class DocumentChunk:
    index: int
    blocks: tuple[DocumentBlock, ...]
    context: str = ""


@dataclass(frozen=True)
class ProcessedDocument:
    filename: str
    format: DocumentFormat
    blocks: tuple[DocumentBlock, ...]
    warnings: tuple[str, ...] = ()
    failed_chunks: tuple[int, ...] = ()
