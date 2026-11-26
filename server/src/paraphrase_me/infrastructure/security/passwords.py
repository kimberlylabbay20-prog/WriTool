import base64
import hashlib
import secrets
from functools import lru_cache

import bcrypt


def _password_material(password: str) -> bytes:
    digest = hashlib.sha256(password.encode("utf-8")).digest()
    return base64.b64encode(digest)


def hash_password(password: str) -> str:
    return bcrypt.hashpw(_password_material(password), bcrypt.gensalt()).decode("ascii")


def verify_password(password: str, password_hash: str) -> bool:
    try:
        return bcrypt.checkpw(
            _password_material(password), password_hash.encode("ascii")
        )
    except (ValueError, TypeError, UnicodeError):
        return False


@lru_cache(maxsize=1)
def dummy_password_hash() -> str:
    return hash_password(secrets.token_urlsafe(24))


def verify_dummy_password(password: str) -> None:
    verify_password(password, dummy_password_hash())
