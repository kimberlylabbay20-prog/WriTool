from functools import lru_cache

from paraphrase_me.application.document_service import DocumentService
from paraphrase_me.application.paraphrasing_service import ParaphrasingService
from paraphrase_me.application.prompts import PromptBuilder
from paraphrase_me.application.usage import UsageTracker
from paraphrase_me.application.writing_tool_service import WritingToolService
from paraphrase_me.core.config import get_settings
from paraphrase_me.domain.paraphrasing.models import (
    ParaphraseMode,
    ParaphraseRequest,
    RewriteStrength,
)
from paraphrase_me.infrastructure.email.sender import EmailSender, build_email_sender
from paraphrase_me.infrastructure.providers import build_provider
from paraphrase_me.infrastructure.security.rate_limit import RateLimiter


@lru_cache
def get_paraphrasing_service() -> ParaphrasingService:
    settings = get_settings()
    return ParaphrasingService(
        provider=build_provider(settings),
        usage=UsageTracker(),
        prompts=PromptBuilder(max_output_tokens=settings.max_output_tokens),
        max_input_chars=settings.max_input_chars,
        max_retries=settings.provider_max_retries,
        retry_delay_seconds=settings.provider_retry_delay_seconds,
    )


@lru_cache
def get_writing_tool_service() -> WritingToolService:
    settings = get_settings()
    return WritingToolService(
        provider=build_provider(settings),
        usage=get_paraphrasing_service().usage,
        max_input_chars=settings.max_input_chars,
        max_retries=settings.provider_max_retries,
        retry_delay_seconds=settings.provider_retry_delay_seconds,
    )


@lru_cache
def get_document_service() -> DocumentService:
    settings = get_settings()
    paraphrasing = get_paraphrasing_service()

    async def rewrite(
        text: str,
        context: str,
        mode: ParaphraseMode,
        strength: RewriteStrength,
    ) -> str:
        metadata = {"context": context} if context else {}
        result = await paraphrasing.paraphrase(
            ParaphraseRequest(
                text=text,
                mode=mode,
                strength=strength,
                metadata=metadata,
            )
        )
        return result.text

    return DocumentService(
        rewrite,
        max_bytes=settings.document_max_bytes,
        chunk_target_chars=settings.document_chunk_target_chars,
        chunk_max_chars=settings.document_chunk_max_chars,
    )


@lru_cache
def get_email_sender() -> EmailSender:
    return build_email_sender(get_settings())


@lru_cache
def get_rate_limiter() -> RateLimiter:
    return RateLimiter()
