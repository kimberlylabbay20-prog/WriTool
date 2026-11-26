import hashlib
import secrets


def new_session_token() -> str:
    return secrets.token_urlsafe(32)


def new_account_token() -> str:
    return secrets.token_urlsafe(32)


def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def hash_session_token(token: str) -> str:
    return hash_token(token)


def hash_account_token(token: str) -> str:
    return hash_token(token)
