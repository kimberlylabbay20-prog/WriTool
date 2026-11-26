from paraphrase_me.core.config import Settings


def test_default_settings_keep_secrets_empty() -> None:
    settings = Settings(_env_file=None)

    assert settings.app_name == "WriTool"
    assert settings.ai_api_key == ""
    assert settings.ai_provider == "none"
    assert settings.api_prefix == "/api/v1"
