import hashlib
from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, Request, status
from fastapi.security import HTTPAuthorizationCredentials
from pydantic import BaseModel, EmailStr, Field

from paraphrase_me.api.auth import bearer_scheme, get_current_user
from paraphrase_me.api.dependencies import get_email_sender, get_rate_limiter
from paraphrase_me.application.accounts_service import AccountService
from paraphrase_me.core.config import Settings, get_settings
from paraphrase_me.domain.accounts.models import UserAccount
from paraphrase_me.infrastructure.db.session import Session, get_db
from paraphrase_me.infrastructure.email.sender import EmailSender
from paraphrase_me.infrastructure.security.rate_limit import RateLimiter

router = APIRouter(tags=["authentication"])


class CredentialsPayload(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)


class EmailPayload(BaseModel):
    email: EmailStr


class UserModel(BaseModel):
    id: UUID
    email: EmailStr
    created_at: datetime


class AuthResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_at: datetime
    verification_email_sent: bool = False
    user: UserModel


class AccountTokenPayload(BaseModel):
    token: str = Field(min_length=16, max_length=200)


class ResetPasswordPayload(BaseModel):
    token: str = Field(min_length=16, max_length=200)
    password: str = Field(min_length=8, max_length=128)


@router.post(
    "/auth/register",
    response_model=AuthResponse,
    status_code=status.HTTP_201_CREATED,
)
def register(
    payload: CredentialsPayload,
    request: Request,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
    email_sender: EmailSender = Depends(get_email_sender),
    rate_limiter: RateLimiter = Depends(get_rate_limiter),
) -> AuthResponse:
    _check_account_email_limit(request, payload.email, settings, rate_limiter)
    result = AccountService(db, settings).register(
        payload.email, payload.password, email_sender
    )
    return _to_response(result.user, result.access_token, result.expires_at, result.verification_email_sent)


@router.post("/auth/login", response_model=AuthResponse)
def login(
    payload: CredentialsPayload,
    request: Request,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
    rate_limiter: RateLimiter = Depends(get_rate_limiter),
) -> AuthResponse:
    _check_login_limit(request, payload.email, settings, rate_limiter)
    result = AccountService(db, settings).authenticate(payload.email, payload.password)
    return _to_response(result.user, result.access_token, result.expires_at, False)


@router.post("/auth/verify-email")
def verify_email(
    payload: AccountTokenPayload,
    request: Request,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
    rate_limiter: RateLimiter = Depends(get_rate_limiter),
) -> dict[str, str]:
    _check_account_email_limit(request, "verification", settings, rate_limiter)
    AccountService(db, settings).verify_email(payload.token)
    return {"status": "verified"}


@router.post(
    "/auth/forgot-password",
    status_code=status.HTTP_202_ACCEPTED,
)
def forgot_password(
    payload: EmailPayload,
    request: Request,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
    email_sender: EmailSender = Depends(get_email_sender),
    rate_limiter: RateLimiter = Depends(get_rate_limiter),
) -> dict[str, str]:
    _check_password_reset_limit(request, payload.email, settings, rate_limiter)
    AccountService(db, settings).request_password_reset(payload.email, email_sender)
    return {"status": "accepted"}


@router.post("/auth/reset-password")
def reset_password(
    payload: ResetPasswordPayload,
    request: Request,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
    rate_limiter: RateLimiter = Depends(get_rate_limiter),
) -> dict[str, str]:
    _check_password_reset_limit(request, "reset", settings, rate_limiter)
    AccountService(db, settings).reset_password(payload.token, payload.password)
    return {"status": "reset"}


@router.post("/auth/logout", status_code=status.HTTP_204_NO_CONTENT)
def logout(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    user: UserAccount = Depends(get_current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> None:
    assert credentials is not None
    AccountService(db, settings).logout(user, credentials.credentials)


def _check_login_limit(
    request: Request,
    email: str,
    settings: Settings,
    rate_limiter: RateLimiter,
) -> None:
    rate_limiter.hit(
        (f"login:{_client_host(request)}", _fingerprint(email)),
        settings.login_rate_limit_per_minute,
        60,
    )


def _check_account_email_limit(
    request: Request,
    email: str,
    settings: Settings,
    rate_limiter: RateLimiter,
) -> None:
    rate_limiter.hit(
        (f"account-email:{_client_host(request)}", _fingerprint(email)),
        settings.account_email_rate_limit_per_minute,
        60,
    )


def _check_password_reset_limit(
    request: Request,
    email: str,
    settings: Settings,
    rate_limiter: RateLimiter,
) -> None:
    rate_limiter.hit(
        (f"password-reset:{_client_host(request)}", _fingerprint(email)),
        settings.password_reset_rate_limit_per_minute,
        60,
    )


def _client_host(request: Request) -> str:
    return request.client.host if request.client is not None else "unknown"


def _fingerprint(value: str) -> str:
    return hashlib.sha256(value.strip().lower().encode("utf-8")).hexdigest()[:16]


def _to_response(
    user: UserAccount,
    token: str,
    expires_at: datetime,
    verification_email_sent: bool,
) -> AuthResponse:
    return AuthResponse(
        access_token=token,
        expires_at=expires_at.replace(tzinfo=timezone.utc),
        verification_email_sent=verification_email_sent,
        user=UserModel(
            id=user.id,
            email=user.email,
            created_at=user.created_at.replace(tzinfo=timezone.utc),
        ),
    )
