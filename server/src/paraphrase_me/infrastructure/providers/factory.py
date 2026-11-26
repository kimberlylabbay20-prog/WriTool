from paraphrase_me.core.config import Settings
from paraphrase_me.domain.paraphrasing.errors import ProviderConfigurationError
from paraphrase_me.domain.paraphrasing.ports import TextProvider

from .local_transform import LocalTransformProvider
from .openai_compatible import GroqProvider, OpenAICompatibleProvider


def build_provider(settings: Settings) -> TextProvider:
    name = settings.provider_name.lower().replace("-", "_")

    if name in {"local", "local_transform", "echo", "rules"}:
        return LocalTransformProvider()

    if not settings.provider_api_key:
        raise ProviderConfigurationError(
            "PARAPHRASE_API_KEY must be set for the selected provider."
        )
    if not settings.provider_model:
        raise ProviderConfigurationError(
            "A model name is required for the configured writing service."
        )

    if name in {"groq", "groq_cloud"}:
        return GroqProvider(
            base_url=settings.provider_base_url,
            api_key=settings.provider_api_key,
            model=settings.provider_model,
            timeout_seconds=settings.provider_timeout_seconds,
        )

    if name in {"openai_compatible", "openai", "custom", "http"}:
        return OpenAICompatibleProvider(
            base_url=settings.provider_base_url,
            api_key=settings.provider_api_key,
            model=settings.provider_model,
            timeout_seconds=settings.provider_timeout_seconds,
        )

    raise ProviderConfigurationError("The configured writing service is not supported.")
