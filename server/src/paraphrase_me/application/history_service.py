from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from paraphrase_me.core.config import Settings
from paraphrase_me.core.errors import NotFoundError
from paraphrase_me.domain.accounts.models import HistoryRecord, UserAccount
from paraphrase_me.infrastructure.db.models import HistoryEntry

from .preferences_service import PreferencesService


class HistoryService:
    def __init__(self, db: Session, settings: Settings) -> None:
        self._db = db
        self._settings = settings
        self._preferences = PreferencesService(db)

    def record(
        self,
        user: UserAccount,
        *,
        original_text: str,
        result_text: str,
        mode: str,
        strength: str = "moderate",
        source: str = "paraphrase",
    ) -> HistoryRecord | None:
        preferences = self._preferences.get(user)
        if not preferences.save_history:
            return None
        if source == "document" and not preferences.keep_documents:
            return None
        limit = self._settings.history_text_limit
        row = HistoryEntry(
            user_id=user.id,
            original_text=original_text[:limit],
            result_text=result_text[:limit],
            mode=mode,
            strength=strength,
            source=source,
            is_saved=False,
        )
        self._db.add(row)
        self._db.commit()
        return _to_record(row)

    def list(
        self,
        user: UserAccount,
        *,
        query: str = "",
        mode: str | None = None,
        source: str | None = None,
        saved: bool | None = None,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[HistoryRecord], int]:
        conditions = [HistoryEntry.user_id == user.id]
        needle = query.strip()
        if needle:
            escaped = needle.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
            pattern = f"%{escaped}%"
            conditions.append(
                or_(
                    HistoryEntry.original_text.ilike(pattern, escape="\\"),
                    HistoryEntry.result_text.ilike(pattern, escape="\\"),
                )
            )
        if mode is not None:
            conditions.append(HistoryEntry.mode == mode)
        if source is not None:
            conditions.append(HistoryEntry.source == source)
        if saved is not None:
            conditions.append(HistoryEntry.is_saved.is_(saved))

        total = int(
            self._db.scalar(
                select(func.count()).select_from(HistoryEntry).where(*conditions)
            )
            or 0
        )
        rows = list(
            self._db.scalars(
                select(HistoryEntry)
                .where(*conditions)
                .order_by(HistoryEntry.created_at.desc(), HistoryEntry.id.desc())
                .limit(limit)
                .offset(offset)
            )
        )
        return [_to_record(row) for row in rows], total

    def get(self, user: UserAccount, entry_id) -> HistoryRecord:
        row = self._owned_entry(user, entry_id)
        if row is None:
            raise NotFoundError("History entry not found.")
        return _to_record(row)

    def set_saved(
        self, user: UserAccount, entry_id, is_saved: bool
    ) -> HistoryRecord:
        row = self._owned_entry(user, entry_id)
        if row is None:
            raise NotFoundError("History entry not found.")
        row.is_saved = is_saved
        self._db.commit()
        return _to_record(row)

    def delete(self, user: UserAccount, entry_id) -> None:
        row = self._owned_entry(user, entry_id)
        if row is None:
            raise NotFoundError("History entry not found.")
        self._db.delete(row)
        self._db.commit()

    def clear(self, user: UserAccount) -> None:
        self._db.query(HistoryEntry).filter(HistoryEntry.user_id == user.id).delete()
        self._db.commit()

    def _owned_entry(self, user: UserAccount, entry_id):
        return self._db.scalar(
            select(HistoryEntry).where(
                HistoryEntry.id == entry_id,
                HistoryEntry.user_id == user.id,
            )
        )


def _to_record(row: HistoryEntry) -> HistoryRecord:
    return HistoryRecord(
        id=row.id,
        original_text=row.original_text,
        result_text=row.result_text,
        mode=row.mode,
        strength=row.strength,
        source=row.source,
        is_saved=bool(row.is_saved),
        created_at=row.created_at,
    )
