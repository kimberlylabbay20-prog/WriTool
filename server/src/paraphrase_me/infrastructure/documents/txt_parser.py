from paraphrase_me.domain.documents.errors import (
    EmptyDocumentError,
    InvalidDocumentError,
)
from paraphrase_me.domain.documents.models import (
    DocumentBlock,
    DocumentFormat,
    ParsedDocument,
)

_ENCODINGS = ("utf-8-sig", "utf-16", "cp1252")


def _decode(data: bytes) -> str:
    for encoding in _ENCODINGS:
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise InvalidDocumentError("The text file could not be decoded.")


class TextDocumentParser:
    format = DocumentFormat.TXT

    def parse(self, data: bytes, filename: str) -> ParsedDocument:
        text = _decode(data)
        if not text.strip():
            raise EmptyDocumentError("The text file is empty.")

        blocks: list[DocumentBlock] = []
        for raw in text.replace("\r\n", "\n").split("\n\n"):
            content = "\n".join(line.strip() for line in raw.splitlines()).strip()
            if not content:
                continue
            if content.startswith("# "):
                blocks.append(
                    DocumentBlock(
                        text=content[2:].strip(),
                        kind="heading",
                        style="Heading 1",
                    )
                )
            else:
                blocks.append(DocumentBlock(text=content))

        if not blocks:
            raise EmptyDocumentError("The text file has no readable paragraphs.")

        return ParsedDocument(filename=filename, format=self.format, blocks=tuple(blocks))
