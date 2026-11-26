import re
import threading
from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta
from uuid import UUID

from sqlalchemy import create_engine, select
from sqlalchemy.orm import sessionmaker

from paraphrase_me.application.accounts_service import AccountService
from paraphrase_me.core.config import get_settings
from paraphrase_me.core.errors import ConflictError
from paraphrase_me.infrastructure.db.base import Base
from paraphrase_me.infrastructure.db.models import (
    AccountToken,
    User,
    UserPreference,
    UserSession,
    utcnow,
)
from paraphrase_me.infrastructure.security.passwords import hash_password, verify_password
from paraphrase_me.infrastructure.security.tokens import hash_account_token


def register(client, email: str, password: str = "StrongPass123"):
    response = client.post(
        "/api/v1/auth/register", json={"email": email, "password": password}
    )
    assert response.status_code == 201, response.text
    return response.json()


def auth_header(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def test_registration_creates_account_with_hashed_password(client, db_session):
    payload = register(client, "Alice@Example.com")

    assert payload["user"]["email"] == "alice@example.com"
    assert payload["token_type"] == "bearer"
    assert UUID(payload["user"]["id"])
    assert payload["access_token"]

    user = db_session.scalar(select(User).where(User.email == "alice@example.com"))
    assert user is not None
    assert user.password_hash != "StrongPass123"
    assert verify_password("StrongPass123", user.password_hash)
    assert user.preferences is not None
    assert user.preferences.save_history is True


def test_registration_does_not_store_plaintext_token(client, db_session):
    payload = register(client, "hash@example.com")
    session = db_session.scalar(select(UserSession))
    assert session is not None
    assert session.token_hash != payload["access_token"]
    assert len(session.token_hash) == 64


def test_duplicate_registration_is_rejected(client):
    register(client, "duplicate@example.com")
    response = client.post(
        "/api/v1/auth/register",
        json={"email": "duplicate@example.com", "password": "StrongPass123"},
    )
    assert response.status_code == 409
    assert response.json()["error"]["code"] == "ConflictError"


def test_login_returns_new_session(client):
    register(client, "login@example.com")
    response = client.post(
        "/api/v1/auth/login",
        json={"email": "login@example.com", "password": "StrongPass123"},
    )
    assert response.status_code == 200
    payload = response.json()
    assert payload["user"]["email"] == "login@example.com"
    assert payload["access_token"]
    assert client.get("/api/v1/me", headers=auth_header(payload["access_token"])).status_code == 200


def test_invalid_credentials_are_rejected(client):
    register(client, "invalid@example.com")

    wrong_password = client.post(
        "/api/v1/auth/login",
        json={"email": "invalid@example.com", "password": "WrongPass123"},
    )
    unknown_email = client.post(
        "/api/v1/auth/login",
        json={"email": "missing@example.com", "password": "StrongPass123"},
    )

    assert wrong_password.status_code == 401
    assert unknown_email.status_code == 401
    assert (
        wrong_password.json()["error"]["message"]
        == unknown_email.json()["error"]["message"]
    )
    assert wrong_password.headers["www-authenticate"] == "Bearer"


def test_invalid_registration_payloads_are_rejected(client):
    invalid_email = client.post(
        "/api/v1/auth/register",
        json={"email": "not-an-email", "password": "StrongPass123"},
    )
    short_password = client.post(
        "/api/v1/auth/register",
        json={"email": "short@example.com", "password": "short"},
    )
    assert invalid_email.status_code == 422
    assert short_password.status_code == 422


def test_logout_revokes_session(client):
    payload = register(client, "logout@example.com")
    token = payload["access_token"]
    assert client.post("/api/v1/auth/logout", headers=auth_header(token)).status_code == 204
    assert client.get("/api/v1/me", headers=auth_header(token)).status_code == 401

    relogin = client.post(
        "/api/v1/auth/login",
        json={"email": "logout@example.com", "password": "StrongPass123"},
    )
    assert relogin.status_code == 200
    assert client.get(
        "/api/v1/me", headers=auth_header(relogin.json()["access_token"])
    ).status_code == 200


def test_expired_session_is_rejected(client, db_session):
    payload = register(client, "expired@example.com")
    token = payload["access_token"]
    session = db_session.scalar(select(UserSession))
    assert session is not None
    session.expires_at = utcnow() - timedelta(seconds=1)
    db_session.commit()

    response = client.get("/api/v1/me", headers=auth_header(token))
    assert response.status_code == 401
    assert "expired" in response.json()["error"]["message"].lower()


def test_protected_endpoints_require_authentication(client):
    for method, path in [
        ("get", "/api/v1/me"),
        ("get", "/api/v1/me/preferences"),
        ("get", "/api/v1/history"),
        ("delete", "/api/v1/history"),
        ("delete", "/api/v1/me"),
    ]:
        response = getattr(client, method)(path)
        assert response.status_code == 401, path


def _token_from_email(message) -> str:
    match = re.search(r"#token=([A-Za-z0-9_-]+)", message.text_body)
    assert match is not None
    return match.group(1)


def test_registration_sends_verification_email_and_verifies_account(
    client, db_session, email_sender
):
    payload = register(client, "verify@example.com")

    assert payload["verification_email_sent"] is True
    assert len(email_sender.messages) == 1
    token = _token_from_email(email_sender.messages[0])
    user = db_session.scalar(select(User).where(User.email == "verify@example.com"))
    assert user is not None
    assert user.email_verified_at is None

    response = client.post("/api/v1/auth/verify-email", json={"token": token})
    assert response.status_code == 200
    assert response.json()["status"] == "verified"
    db_session.refresh(user)
    assert user.email_verified_at is not None
    assert db_session.scalar(select(AccountToken)) is not None


def test_password_reset_revokes_sessions_and_allows_new_login(
    client, db_session, email_sender
):
    payload = register(client, "reset@example.com")
    old_token = payload["access_token"]

    requested = client.post(
        "/api/v1/auth/forgot-password", json={"email": "reset@example.com"}
    )
    assert requested.status_code == 202
    assert len(email_sender.messages) == 2
    reset_token = _token_from_email(email_sender.messages[1])

    reset = client.post(
        "/api/v1/auth/reset-password",
        json={"token": reset_token, "password": "NewStrongPass123"},
    )
    assert reset.status_code == 200
    assert client.get("/api/v1/me", headers=auth_header(old_token)).status_code == 401

    old_password = client.post(
        "/api/v1/auth/login",
        json={"email": "reset@example.com", "password": "StrongPass123"},
    )
    new_password = client.post(
        "/api/v1/auth/login",
        json={"email": "reset@example.com", "password": "NewStrongPass123"},
    )
    assert old_password.status_code == 401
    assert new_password.status_code == 200


def test_unknown_password_reset_does_not_send_email(client, email_sender):
    response = client.post(
        "/api/v1/auth/forgot-password", json={"email": "missing@example.com"}
    )
    assert response.status_code == 202
    assert response.json()["status"] == "accepted"
    assert email_sender.messages == []


def test_verification_token_cannot_be_reused(client, db_session, email_sender):
    register(client, "verify-reuse@example.com")
    token = _token_from_email(email_sender.messages[0])

    first = client.post("/api/v1/auth/verify-email", json={"token": token})
    second = client.post("/api/v1/auth/verify-email", json={"token": token})

    assert first.status_code == 200
    assert second.status_code == 409
    assert second.json()["error"]["code"] == "ConflictError"
    user = db_session.scalar(select(User).where(User.email == "verify-reuse@example.com"))
    db_session.refresh(user)
    assert user.email_verified_at is not None


def test_password_reset_token_cannot_be_reused(client, db_session, email_sender):
    register(client, "reset-reuse@example.com")
    client.post(
        "/api/v1/auth/forgot-password", json={"email": "reset-reuse@example.com"}
    )
    token = _token_from_email(email_sender.messages[1])

    first = client.post(
        "/api/v1/auth/reset-password",
        json={"token": token, "password": "FirstNewStrongPass123"},
    )
    second = client.post(
        "/api/v1/auth/reset-password",
        json={"token": token, "password": "SecondNewStrongPass123"},
    )

    assert first.status_code == 200
    assert second.status_code == 409
    assert second.json()["error"]["code"] == "ConflictError"
    user = db_session.scalar(select(User).where(User.email == "reset-reuse@example.com"))
    db_session.refresh(user)
    assert verify_password("FirstNewStrongPass123", user.password_hash)
    assert not verify_password("SecondNewStrongPass123", user.password_hash)


def test_expired_verification_token_is_rejected(client, db_session, email_sender):
    register(client, "verify-expired@example.com")
    token = _token_from_email(email_sender.messages[0])
    account_token = db_session.scalar(
        select(AccountToken).where(AccountToken.purpose == "email_verification")
    )
    account_token.expires_at = utcnow() - timedelta(seconds=1)
    db_session.commit()

    response = client.post("/api/v1/auth/verify-email", json={"token": token})

    assert response.status_code == 409
    assert response.json()["error"]["code"] == "ConflictError"
    user = db_session.scalar(select(User).where(User.email == "verify-expired@example.com"))
    db_session.refresh(user)
    assert user.email_verified_at is None


def test_expired_password_reset_token_is_rejected(client, db_session, email_sender):
    register(client, "reset-expired@example.com")
    client.post(
        "/api/v1/auth/forgot-password", json={"email": "reset-expired@example.com"}
    )
    token = _token_from_email(email_sender.messages[1])
    account_token = db_session.scalar(
        select(AccountToken).where(AccountToken.purpose == "password_reset")
    )
    account_token.expires_at = utcnow() - timedelta(seconds=1)
    db_session.commit()

    response = client.post(
        "/api/v1/auth/reset-password",
        json={"token": token, "password": "ExpiredNewPass123"},
    )

    assert response.status_code == 409
    assert response.json()["error"]["code"] == "ConflictError"
    user = db_session.scalar(select(User).where(User.email == "reset-expired@example.com"))
    db_session.refresh(user)
    assert verify_password("StrongPass123", user.password_hash)


def test_account_tokens_reject_wrong_purpose(client, db_session, email_sender):
    register(client, "wrong-purpose@example.com")
    verification_token = _token_from_email(email_sender.messages[0])

    reset_with_verification_token = client.post(
        "/api/v1/auth/reset-password",
        json={"token": verification_token, "password": "WrongPurposePass123"},
    )
    assert reset_with_verification_token.status_code == 409
    assert reset_with_verification_token.json()["error"]["code"] == "ConflictError"

    client.post(
        "/api/v1/auth/forgot-password", json={"email": "wrong-purpose@example.com"}
    )
    reset_token = _token_from_email(email_sender.messages[1])
    verify_with_reset_token = client.post(
        "/api/v1/auth/verify-email", json={"token": reset_token}
    )
    assert verify_with_reset_token.status_code == 409
    assert verify_with_reset_token.json()["error"]["code"] == "ConflictError"

    user = db_session.scalar(select(User).where(User.email == "wrong-purpose@example.com"))
    db_session.refresh(user)
    assert user.email_verified_at is None
    assert verify_password("StrongPass123", user.password_hash)


def _file_session_factory(tmp_path):
    engine = create_engine(
        f"sqlite:///{tmp_path / 'account_tokens.db'}",
        connect_args={"check_same_thread": False, "timeout": 30},
    )
    Base.metadata.create_all(engine)
    return sessionmaker(bind=engine, expire_on_commit=False), engine


def _seed_concurrent_token(session_factory, purpose: str, email: str) -> str:
    token = f"concurrent-{purpose}-token"
    session = session_factory()
    try:
        user = User(email=email, password_hash=hash_password("StrongPass123"))
        session.add(user)
        session.flush()
        session.add(UserPreference(user_id=user.id))
        session.add(
            AccountToken(
                user_id=user.id,
                purpose=purpose,
                token_hash=hash_account_token(token),
                created_at=utcnow(),
                expires_at=utcnow() + timedelta(minutes=10),
            )
        )
        session.commit()
    finally:
        session.close()
    return token


def _consume_concurrently(session_factory, purpose: str, token: str) -> list[str]:
    barrier = threading.Barrier(2)
    settings = get_settings()

    def attempt() -> str:
        session = session_factory()
        try:
            barrier.wait(timeout=10)
            service = AccountService(session, settings)
            if purpose == "email_verification":
                service.verify_email(token)
            else:
                service.reset_password(token, "ConcurrentNewStrongPass123")
            return "success"
        except ConflictError:
            return "conflict"
        finally:
            session.close()

    with ThreadPoolExecutor(max_workers=2) as executor:
        return list(executor.map(lambda _: attempt(), range(2)))


def test_concurrent_verification_token_consumption_succeeds_once(tmp_path):
    session_factory, engine = _file_session_factory(tmp_path)
    token = _seed_concurrent_token(
        session_factory, "email_verification", "verify-concurrent@example.com"
    )
    try:
        results = _consume_concurrently(session_factory, "email_verification", token)
        assert sorted(results) == ["conflict", "success"]

        session = session_factory()
        try:
            account_token = session.scalar(select(AccountToken))
            user = session.scalar(
                select(User).where(User.email == "verify-concurrent@example.com")
            )
            assert account_token is not None
            assert account_token.used_at is not None
            assert user is not None
            assert user.email_verified_at is not None
        finally:
            session.close()
    finally:
        engine.dispose()


def test_concurrent_password_reset_token_consumption_succeeds_once(tmp_path):
    session_factory, engine = _file_session_factory(tmp_path)
    token = _seed_concurrent_token(
        session_factory, "password_reset", "reset-concurrent@example.com"
    )
    try:
        results = _consume_concurrently(session_factory, "password_reset", token)
        assert sorted(results) == ["conflict", "success"]

        session = session_factory()
        try:
            account_token = session.scalar(select(AccountToken))
            user = session.scalar(
                select(User).where(User.email == "reset-concurrent@example.com")
            )
            assert account_token is not None
            assert account_token.used_at is not None
            assert user is not None
            assert verify_password("ConcurrentNewStrongPass123", user.password_hash)
        finally:
            session.close()
    finally:
        engine.dispose()
