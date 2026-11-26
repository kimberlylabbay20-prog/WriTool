import re
from pathlib import Path

from fastapi import APIRouter, Depends, File, Form, Response, UploadFile
from pydantic import BaseModel, Field

from paraphrase_me.api.auth import get_optional_user
from paraphrase_me.api.dependencies import get_document_service
from paraphrase_me.application.document_service import DocumentService
from paraphrase_me.application.history_service import HistoryService
from paraphrase_me.core.config import Settings, get_settings
from paraphrase_me.domain.accounts.models import UserAccount
from paraphrase_me.domain.documents.errors import FileTooLargeError
from paraphrase_me.domain.documents.models import (
    PLANNED_FORMATS,
    SUPPORTED_EXPORT_FORMATS,
    SUPPORTED_IMPORT_FORMATS,
    DocumentBlock,
    DocumentFormat,
    ParsedDocument,
    ProcessedDocument,
)
from paraphrase_me.domain.paraphrasing.models import ParaphraseMode, RewriteStrength
from paraphrase_me.infrastructure.db.session import Session, get_db

router = APIRouter(tags=["documents"])


class DocumentBlockModel(BaseModel):
    text: str
    kind: str = "paragraph"
    style: str = "Normal"
    bold: bool = False
    italic: bool = False
    underline: bool = False


class DocumentPayload(BaseModel):
    filename: str
    format: DocumentFormat
    blocks: list[DocumentBlockModel]
    warnings: list[str] = Field(default_factory=list)
    failed_chunks: list[int] = Field(default_factory=list)


class ExportRequest(BaseModel):
    filename: str
    format: DocumentFormat
    blocks: list[DocumentBlockModel]


class FormatStatus(BaseModel):
    name: str
    status: str


@router.get("/documents/formats", response_model=list[FormatStatus])
def formats() -> list[FormatStatus]:
    supported = dict.fromkeys((*SUPPORTED_IMPORT_FORMATS, *SUPPORTED_EXPORT_FORMATS))
    return [FormatStatus(name=format.value, status="supported") for format in supported] + [
        FormatStatus(name=format.value, status="planned") for format in PLANNED_FORMATS
    ]


@router.post("/documents/import", response_model=DocumentPayload)
async def import_document(
    file: UploadFile = File(...),
    service: DocumentService = Depends(get_document_service),
    settings: Settings = Depends(get_settings),
) -> DocumentPayload:
    try:
        data = await _read_upload(file, settings.document_max_bytes)
        parsed = service.import_document(data, file.filename or "")
    finally:
        await file.close()
    return _to_payload(parsed)


@router.post("/documents/process", response_model=DocumentPayload)
async def process_document(
    file: UploadFile = File(...),
    mode: ParaphraseMode = Form(ParaphraseMode.STANDARD),
    strength: RewriteStrength = Form(RewriteStrength.MODERATE),
    service: DocumentService = Depends(get_document_service),
    user: UserAccount | None = Depends(get_optional_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> DocumentPayload:
    try:
        data = await _read_upload(file, settings.document_max_bytes)
        original = service.import_document(data, file.filename or "")
        processed = await service.process_document(
            data,
            file.filename or "",
            mode=mode,
            strength=strength,
        )
    finally:
        await file.close()
    if user is not None:
        HistoryService(db, settings).record(
            user,
            original_text=_join_blocks(original),
            result_text=_join_blocks(processed),
            mode=mode.value,
            strength=strength.value,
            source="document",
        )
    return _to_payload(processed)


@router.post("/documents/export")
async def export_document(
    payload: ExportRequest,
    service: DocumentService = Depends(get_document_service),
) -> Response:
    document = ParsedDocument(
        filename=payload.filename,
        format=payload.format,
        blocks=tuple(_to_block(block) for block in payload.blocks),
    )
    data = service.export_document(document, payload.format)
    media_type = (
        "text/plain"
        if payload.format is DocumentFormat.TXT
        else "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
    )
    filename = _download_name(payload.filename, payload.format)
    return Response(
        content=data,
        media_type=media_type,
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


async def _read_upload(file: UploadFile, max_bytes: int) -> bytes:
    chunks: list[bytes] = []
    total = 0
    while True:
        chunk = await file.read(64 * 1024)
        if not chunk:
            break
        total += len(chunk)
        if total > max_bytes:
            raise FileTooLargeError(
                f"Files must be {max_bytes // (1024 * 1024)} MB or smaller."
            )
        chunks.append(chunk)
    return b"".join(chunks)


def _to_block(block: DocumentBlockModel) -> DocumentBlock:
    return DocumentBlock(
        text=block.text,
        kind=block.kind,
        style=block.style,
        bold=block.bold,
        italic=block.italic,
        underline=block.underline,
    )


def _to_payload(document: ParsedDocument | ProcessedDocument) -> DocumentPayload:
    return DocumentPayload(
        filename=document.filename,
        format=document.format,
        blocks=[
            DocumentBlockModel(
                text=block.text,
                kind=block.kind,
                style=block.style,
                bold=block.bold,
                italic=block.italic,
                underline=block.underline,
            )
            for block in document.blocks
        ],
        warnings=list(document.warnings),
        failed_chunks=(
            list(document.failed_chunks)
            if isinstance(document, ProcessedDocument)
            else []
        ),
    )


def _join_blocks(document: ParsedDocument | ProcessedDocument) -> str:
    return "\n\n".join(block.text for block in document.blocks)


def _download_name(filename: str, format: DocumentFormat) -> str:
    base = Path(filename).stem or "document"
    safe = re.sub(r"[^A-Za-z0-9._-]+", "_", base).strip("._") or "document"
    return f"{safe}_rewritten.{format.value}"
