from functools import lru_cache

from pydantic import field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    app_name: str = "WriTool"
    environment: str = "development"
    log_level: str = "INFO"
    api_prefix: str = "/api/v1"

    postgres_db: str = "paraphrase_me"
    postgres_user: str = "paraphrase_me"
    postgres_password: str = ""
    database_url: str = (
        "postgresql+psycopg://paraphrase_me:paraphrase_me@localhost:5433/paraphrase_me"
    )

    paraphrase_provider: str = ""
    paraphrase_api_key: str = ""
    paraphrase_model: str = ""
    paraphrase_base_url: str = ""
    provider_timeout_seconds: float = 20.0
    provider_max_retries: int = 2
    provider_retry_delay_seconds: float = 0.5
    max_input_chars: int = 8000
    max_output_tokens: int = 1200
    document_max_bytes: int = 10 * 1024 * 1024
    document_chunk_target_chars: int = 2500
    document_chunk_max_chars: int = 4000
    session_ttl_minutes: int = 60 * 24 * 30
    history_text_limit: int = 8000
    account_token_ttl_minutes: int = 10
    login_rate_limit_per_minute: int = 10
    account_email_rate_limit_per_minute: int = 10
    password_reset_rate_limit_per_minute: int = 10
    public_api_rate_limit_per_minute: int = 240

    email_backend: str = "file"
    email_file_dir: str = ".email-outbox"
    smtp_host: str = ""
    smtp_port: int = 587
    smtp_from_email: str = "noreply@writool.local"
    smtp_username: str = ""
    smtp_password: str = ""
    smtp_use_tls: bool = True
    smtp_use_ssl: bool = False
    smtp_timeout_seconds: float = 10.0
    confirmation_base_url: str = "http://127.0.0.1:8000"

    ai_provider: str = "none"
    ai_api_key: str = ""
    ai_model: str = ""

    @field_validator("log_level")
    @classmethod
    def normalize_log_level(cls, value: str) -> str:
        normalized = value.strip().upper()
        allowed = {"CRITICAL", "ERROR", "WARNING", "INFO", "DEBUG", "NOTSET"}
        if normalized not in allowed:
            raise ValueError(f"log_level must be one of {sorted(allowed)}")
        return normalized

    @model_validator(mode="after")
    def validate_settings(self) -> "Settings":
        default_database_url = (
            "postgresql+psycopg://paraphrase_me:paraphrase_me@localhost:5433/paraphrase_me"
        )
        if self.provider_name != "local_transform" and not self.provider_api_key:
            raise ValueError("PARAPHRASE_API_KEY must be set for the selected provider")
        if self.is_production:
            if not self.database_url or self.database_url == default_database_url:
                raise ValueError("DATABASE_URL must be set to a production database")
            if not self.postgres_password:
                raise ValueError("POSTGRES_PASSWORD must be set in production")
        if self.email_backend not in {"file", "smtp"}:
            raise ValueError("EMAIL_BACKEND must be file or smtp")
        if self.email_backend == "smtp":
            if not self.smtp_host:
                raise ValueError("SMTP_HOST must be set when EMAIL_BACKEND is smtp")
            if not self.smtp_from_email:
                raise ValueError("SMTP_FROM_EMAIL must be set when EMAIL_BACKEND is smtp")
            if self.is_production and not self.confirmation_base_url.lower().startswith("https://"):
                raise ValueError("CONFIRMATION_BASE_URL must use HTTPS in production")
        if self.session_ttl_minutes < 1:
            raise ValueError("SESSION_TTL_MINUTES must be positive")
        if self.account_token_ttl_minutes < 1:
            raise ValueError("ACCOUNT_TOKEN_TTL_MINUTES must be positive")
        if self.login_rate_limit_per_minute < 1:
            raise ValueError("LOGIN_RATE_LIMIT_PER_MINUTE must be positive")
        if self.account_email_rate_limit_per_minute < 1:
            raise ValueError("ACCOUNT_EMAIL_RATE_LIMIT_PER_MINUTE must be positive")
        if self.password_reset_rate_limit_per_minute < 1:
            raise ValueError("PASSWORD_RESET_RATE_LIMIT_PER_MINUTE must be positive")
        if self.public_api_rate_limit_per_minute < 1:
            raise ValueError("PUBLIC_API_RATE_LIMIT_PER_MINUTE must be positive")
        if self.max_input_chars < 1:
            raise ValueError("MAX_INPUT_CHARS must be positive")
        if self.max_output_tokens < 1:
            raise ValueError("MAX_OUTPUT_TOKENS must be positive")
        if self.document_max_bytes < 1:
            raise ValueError("DOCUMENT_MAX_BYTES must be positive")
        return self

    @property
    def is_production(self) -> bool:
        return self.environment.lower() == "production"

    @property
    def provider_name(self) -> str:
        selected = (self.paraphrase_provider or self.ai_provider or "").strip()
        if not selected or selected.lower() == "none":
            return "local_transform"
        return selected.lower().replace("-", "_")

    @property
    def provider_base_url(self) -> str:
        configured = self.paraphrase_base_url.strip()
        if configured:
            return configured.rstrip("/")
        if self.provider_name == "groq":
            return "https://api.groq.com/openai/v1"
        return "https://api.openai.com/v1"

    @property
    def provider_api_key(self) -> str:
        return self.paraphrase_api_key or self.ai_api_key

    @property
    def provider_model(self) -> str:
        if self.paraphrase_model or self.ai_model:
            return self.paraphrase_model or self.ai_model
        if self.provider_name == "local_transform":
            return "local-rules-v1"
        return ""


@lru_cache
def get_settings() -> Settings:
    return Settings()
