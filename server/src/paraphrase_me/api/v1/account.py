from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, status
from pydantic import BaseModel, EmailStr

from paraphrase_me.api.auth import get_current_user
from paraphrase_me.application.accounts_service import AccountService
from paraphrase_me.application.preferences_service import PreferencesService
from paraphrase_me.core.config import Settings, get_settings
from paraphrase_me.domain.accounts.models import (
    LanguagePreference,
    ThemePreference,
    UserAccount,
    UserPreferences,
)
from paraphrase_me.infrastructure.db.session import Session, get_db

router = APIRouter(tags=["account"])


class UserModel(BaseModel):
    id: UUID
    email: EmailStr
    created_at: datetime


class PreferencesModel(BaseModel):
    theme: ThemePreference
    language: LanguagePreference
    save_history: bool
    keep_documents: bool


class PreferencesPayload(BaseModel):
    theme: ThemePreference | None = None
    language: LanguagePreference | None = None
    save_history: bool | None = None
    keep_documents: bool | None = None


@router.get("/me", response_model=UserModel)
def current_user(user: UserAccount = Depends(get_current_user)) -> UserModel:
    return UserModel(
        id=user.id,
        email=user.email,
        created_at=user.created_at.replace(tzinfo=timezone.utc),
    )


@router.delete("/me", status_code=status.HTTP_204_NO_CONTENT)
def delete_account(
    user: UserAccount = Depends(get_current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> None:
    AccountService(db, settings).delete_account(user)


@router.get("/me/preferences", response_model=PreferencesModel)
def get_preferences(
    user: UserAccount = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> PreferencesModel:
    return _to_model(PreferencesService(db).get(user))


@router.put("/me/preferences", response_model=PreferencesModel)
def update_preferences(
    payload: PreferencesPayload,
    user: UserAccount = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> PreferencesModel:
    return _to_model(
        PreferencesService(db).update(
            user,
            theme=payload.theme,
            language=payload.language,
            save_history=payload.save_history,
            keep_documents=payload.keep_documents,
        )
    )


def _to_model(preferences: UserPreferences) -> PreferencesModel:
    return PreferencesModel(
        theme=preferences.theme,
        language=preferences.language,
        save_history=preferences.save_history,
        keep_documents=preferences.keep_documents,
    )
