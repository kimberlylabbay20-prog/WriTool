import pytest
from pydantic import ValidationError

from paraphrase_me.core.config import Settings


def test_production_rejects_default_database_url():
    with pytest.raises(ValidationError, match="DATABASE_URL"):
        Settings(
            _env_file=None,
            environment="production",
            postgres_password="secret",
        )


def test_production_requires_database_password():
    with pytest.raises(ValidationError, match="POSTGRES_PASSWORD"):
        Settings(
            _env_file=None,
            environment="production",
            database_url="postgresql+psycopg://user:secret@db:5432/paraphrase_me",
        )


def test_production_requires_provider_key_for_remote_provider():
    with pytest.raises(ValidationError, match="PARAPHRASE_API_KEY"):
        Settings(
            _env_file=None,
            environment="production",
            database_url="postgresql+psycopg://user:secret@db:5432/paraphrase_me",
            postgres_password="secret",
            paraphrase_provider="openai",
        )


def test_production_accepts_explicit_local_configuration():
    settings = Settings(
        _env_file=None,
        environment="production",
        database_url="postgresql+psycopg://user:secret@db:5432/paraphrase_me",
        postgres_password="secret",
        paraphrase_provider="local_transform",
    )
    assert settings.is_production
    assert settings.log_level == "INFO"
