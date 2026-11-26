from sqlalchemy.orm import Session

from paraphrase_me.domain.accounts.models import (
    LanguagePreference,
    ThemePreference,
    UserAccount,
    UserPreferences,
)
from paraphrase_me.infrastructure.db.models import UserPreference, utcnow


class PreferencesService:
    def __init__(self, db: Session) -> None:
        self._db = db

    def get(self, user: UserAccount) -> UserPreferences:
        row = self._db.get(UserPreference, user.id)
        if row is None:
            row = UserPreference(user_id=user.id)
            self._db.add(row)
            self._db.commit()
        return _to_preferences(row)

    def update(
        self,
        user: UserAccount,
        *,
        theme: ThemePreference | None = None,
        language: LanguagePreference | None = None,
        save_history: bool | None = None,
        keep_documents: bool | None = None,
    ) -> UserPreferences:
        row = self._db.get(UserPreference, user.id)
        if row is None:
            row = UserPreference(user_id=user.id)
            self._db.add(row)
        if theme is not None:
            row.theme = theme.value
        if language is not None:
            row.language = language.value
        if save_history is not None:
            row.save_history = save_history
        if keep_documents is not None:
            row.keep_documents = keep_documents
        row.updated_at = utcnow()
        self._db.commit()
        return _to_preferences(row)


def _to_preferences(row: UserPreference) -> UserPreferences:
    return UserPreferences(
        theme=ThemePreference(row.theme),
        language=LanguagePreference(row.language),
        save_history=bool(row.save_history),
        keep_documents=bool(row.keep_documents),
    )
