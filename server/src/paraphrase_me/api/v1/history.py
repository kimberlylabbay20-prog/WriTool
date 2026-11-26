from datetime import datetime, timezone
from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Query, status
from pydantic import BaseModel

from paraphrase_me.api.auth import get_current_user
from paraphrase_me.application.history_service import HistoryService
from paraphrase_me.core.config import Settings, get_settings
from paraphrase_me.domain.accounts.models import HistoryRecord, UserAccount
from paraphrase_me.domain.paraphrasing.models import ParaphraseMode
from paraphrase_me.infrastructure.db.session import Session, get_db

router = APIRouter(tags=["history"])


class HistoryItemModel(BaseModel):
    id: UUID
    original_text: str
    result_text: str
    mode: str
    strength: str
    source: str
    is_saved: bool
    created_at: datetime


class HistoryPageModel(BaseModel):
    items: list[HistoryItemModel]
    total: int
    limit: int
    offset: int


class SavedPayload(BaseModel):
    is_saved: bool


@router.get("/history", response_model=HistoryPageModel)
def list_history(
    query: str = Query(default="", max_length=200),
    mode: ParaphraseMode | None = None,
    source: Literal["paraphrase", "document"] | None = None,
    saved: bool | None = None,
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    user: UserAccount = Depends(get_current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> HistoryPageModel:
    items, total = HistoryService(db, settings).list(
        user,
        query=query,
        mode=None if mode is None else mode.value,
        source=source,
        saved=saved,
        limit=limit,
        offset=offset,
    )
    return HistoryPageModel(
        items=[_to_model(item) for item in items],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.delete("/history", status_code=status.HTTP_204_NO_CONTENT)
def clear_history(
    user: UserAccount = Depends(get_current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> None:
    HistoryService(db, settings).clear(user)


@router.delete("/history/{entry_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_history_entry(
    entry_id: UUID,
    user: UserAccount = Depends(get_current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> None:
    HistoryService(db, settings).delete(user, entry_id)


@router.patch("/history/{entry_id}", response_model=HistoryItemModel)
def set_saved(
    entry_id: UUID,
    payload: SavedPayload,
    user: UserAccount = Depends(get_current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> HistoryItemModel:
    return _to_model(HistoryService(db, settings).set_saved(user, entry_id, payload.is_saved))


def _to_model(record: HistoryRecord) -> HistoryItemModel:
    return HistoryItemModel(
        id=record.id,
        original_text=record.original_text,
        result_text=record.result_text,
        mode=record.mode,
        strength=record.strength,
        source=record.source,
        is_saved=record.is_saved,
        created_at=record.created_at.replace(tzinfo=timezone.utc),
    )
