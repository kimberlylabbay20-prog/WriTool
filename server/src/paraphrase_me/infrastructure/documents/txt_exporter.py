from paraphrase_me.domain.documents.models import ParsedDocument, ProcessedDocument


def export_txt(document: ParsedDocument | ProcessedDocument) -> bytes:
    lines: list[str] = []
    for block in document.blocks:
        if block.is_heading:
            lines.append(f"# {block.text}")
        else:
            lines.append(block.text)
    return ("\n\n".join(lines) + "\n").encode("utf-8")
