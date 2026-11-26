from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from paraphrase_me.application.accounts_service import AccountService
from paraphrase_me.core.config import Settings, get_settings
from paraphrase_me.core.errors import AuthenticationError
from paraphrase_me.domain.accounts.models import UserAccount
from paraphrase_me.infrastructure.db.session import Session, get_db

bearer_scheme = HTTPBearer(auto_error=False)


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> UserAccount:
    user = _resolve(credentials, db, settings)
    if user is None:
        raise AuthenticationError("Authentication required.")
    return user


def get_optional_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> UserAccount | None:
    return _resolve(credentials, db, settings)


def _resolve(
    credentials: HTTPAuthorizationCredentials | None,
    db: Session,
    settings: Settings,
) -> UserAccount | None:
    if credentials is None:
        return None
    if credentials.scheme.lower() != "bearer":
        return None
    return AccountService(db, settings).resolve_user(credentials.credentials)
