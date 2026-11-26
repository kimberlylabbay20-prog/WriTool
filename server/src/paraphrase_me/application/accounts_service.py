import logging
from dataclasses import dataclass
from datetime import datetime, timedelta
from urllib.parse import quote
from uuid import UUID

from sqlalchemy import select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from paraphrase_me.core.config import Settings
from paraphrase_me.core.errors import AuthenticationError, ConflictError
from paraphrase_me.domain.accounts.models import UserAccount
from paraphrase_me.infrastructure.db.models import (
    AccountToken,
    User,
    UserPreference,
    UserSession,
    utcnow,
)
from paraphrase_me.infrastructure.email.sender import (
    EmailDeliveryError,
    EmailSender,
    password_reset_email,
    verification_email,
)
from paraphrase_me.infrastructure.security.passwords import (
    hash_password,
    verify_dummy_password,
    verify_password,
)
from paraphrase_me.infrastructure.security.tokens import (
    hash_account_token,
    hash_session_token,
    new_account_token,
    new_session_token,
)

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class AuthResult:
    user: UserAccount
    access_token: str
    expires_at: datetime
    verification_email_sent: bool = False


class AccountService:
    def __init__(self, db: Session, settings: Settings) -> None:
        self._db = db
        self._settings = settings

    def register(
        self,
        email: str,
        password: str,
        email_sender: EmailSender,
    ) -> AuthResult:
        normalized = email.strip().lower()
        existing = self._db.scalar(select_user_by_email(self._db, normalized))
        if existing is not None:
            raise ConflictError("An account with this email already exists.")

        user = User(email=normalized, password_hash=hash_password(password))
        self._db.add(user)
        self._db.flush()
        self._db.add(UserPreference(user_id=user.id))
        token, expires_at = self._issue_session(user)
        try:
            self._db.commit()
        except IntegrityError:
            self._db.rollback()
            raise ConflictError("An account with this email already exists.") from None

        verification_token = self._issue_account_token(user, "email_verification")
        self._db.commit()
        sent = self._send_email_safely(
            email_sender,
            verification_email(
                user.email,
                self._account_url("verify-email", verification_token),
            ),
            "email_verification",
        )
        return AuthResult(_to_account(user), token, expires_at, sent)

    def authenticate(self, email: str, password: str) -> AuthResult:
        normalized = email.strip().lower()
        user = self._db.scalar(select_user_by_email(self._db, normalized))
        if user is None:
            verify_dummy_password(password)
            raise AuthenticationError("Invalid email or password.")
        if not verify_password(password, user.password_hash):
            raise AuthenticationError("Invalid email or password.")
        token, expires_at = self._issue_session(user)
        self._db.commit()
        return AuthResult(_to_account(user), token, expires_at)

    def request_password_reset(self, email: str, email_sender: EmailSender) -> bool:
        normalized = email.strip().lower()
        user = self._db.scalar(select_user_by_email(self._db, normalized))
        if user is None:
            return False
        token = self._issue_account_token(user, "password_reset")
        self._db.commit()
        return self._send_email_safely(
            email_sender,
            password_reset_email(
                user.email,
                self._account_url("reset-password", token),
            ),
            "password_reset",
        )

    def verify_email(self, token: str) -> None:
        now = utcnow()
        user_id = self._consume_account_token(
            token,
            "email_verification",
            now,
            "This verification link is invalid or has expired.",
        )
        user = self._db.get(User, user_id)
        if user is None:
            self._db.rollback()
            raise ConflictError("This verification link is invalid or has expired.")
        user.email_verified_at = now
        self._db.commit()

    def reset_password(self, token: str, password: str) -> None:
        now = utcnow()
        user_id = self._consume_account_token(
            token,
            "password_reset",
            now,
            "This password reset link is invalid or has expired.",
        )
        user = self._db.get(User, user_id)
        if user is None:
            self._db.rollback()
            raise ConflictError("This password reset link is invalid or has expired.")
        user.password_hash = hash_password(password)
        for session in user.sessions:
            if session.revoked_at is None:
                session.revoked_at = now
        self._db.commit()

    def resolve_user(self, token: str) -> UserAccount:
        token_hash = hash_session_token(token)
        session = self._db.scalar(
            select_active_session(self._db, token_hash)
        )
        if session is None:
            raise AuthenticationError("Your session has expired. Please sign in again.")
        session.last_used_at = utcnow()
        self._db.commit()
        user = self._db.get(User, session.user_id)
        if user is None:
            raise AuthenticationError("Your session has expired. Please sign in again.")
        return _to_account(user)

    def logout(self, user: UserAccount, token: str) -> None:
        token_hash = hash_session_token(token)
        session = self._db.scalar(
            select_active_session(self._db, token_hash)
        )
        if session is None or session.user_id != user.id:
            raise AuthenticationError("Your session has expired. Please sign in again.")
        session.revoked_at = utcnow()
        self._db.commit()

    def delete_account(self, user: UserAccount) -> None:
        row = self._db.get(User, user.id)
        if row is None:
            return
        self._db.delete(row)
        self._db.commit()

    def _consume_account_token(
        self,
        token: str,
        purpose: str,
        now: datetime,
        error_message: str,
    ) -> UUID:
        token_hash = hash_account_token(token)
        result = self._db.execute(
            update(AccountToken)
            .where(
                AccountToken.token_hash == token_hash,
                AccountToken.purpose == purpose,
                AccountToken.used_at.is_(None),
                AccountToken.expires_at > now,
            )
            .values(used_at=now)
            .execution_options(synchronize_session=False)
        )
        if result.rowcount != 1:
            raise ConflictError(error_message)
        user_id = self._db.scalar(
            select(AccountToken.user_id).where(
                AccountToken.token_hash == token_hash,
                AccountToken.purpose == purpose,
            )
        )
        if user_id is None:
            self._db.rollback()
            raise ConflictError(error_message)
        return user_id

    def _issue_session(self, user: User) -> tuple[str, datetime]:
        token = new_session_token()
        expires_at = utcnow() + timedelta(minutes=self._settings.session_ttl_minutes)
        self._db.add(
            UserSession(
                user_id=user.id,
                token_hash=hash_session_token(token),
                expires_at=expires_at,
            )
        )
        return token, expires_at

    def _issue_account_token(self, user: User, purpose: str) -> str:
        now = utcnow()
        existing = self._db.scalars(
            select(AccountToken).where(
                AccountToken.user_id == user.id,
                AccountToken.purpose == purpose,
                AccountToken.used_at.is_(None),
            )
        ).all()
        for row in existing:
            row.used_at = now
        token = new_account_token()
        self._db.add(
            AccountToken(
                user_id=user.id,
                purpose=purpose,
                token_hash=hash_account_token(token),
                created_at=now,
                expires_at=now
                + timedelta(minutes=self._settings.account_token_ttl_minutes),
            )
        )
        self._db.flush()
        return token

    def _account_url(self, page: str, token: str) -> str:
        base_url = self._settings.confirmation_base_url.rstrip("/")
        return f"{base_url}/{page}#token={quote(token)}"

    def _send_email_safely(
        self,
        email_sender: EmailSender,
        message,
        purpose: str,
    ) -> bool:
        try:
            email_sender.send(message)
            return True
        except EmailDeliveryError:
            logger.warning("account_email_delivery_failed", extra={"purpose": purpose})
            return False


def select_user_by_email(db: Session, email: str):
    return select(User).where(User.email == email)


def select_active_session(db: Session, token_hash: str):
    return select(UserSession).where(
        UserSession.token_hash == token_hash,
        UserSession.revoked_at.is_(None),
        UserSession.expires_at > utcnow(),
    )


def _to_account(user: User) -> UserAccount:
    return UserAccount(id=user.id, email=user.email, created_at=user.created_at)
