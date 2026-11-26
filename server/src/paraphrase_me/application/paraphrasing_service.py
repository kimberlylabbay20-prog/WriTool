import asyncio
from collections.abc import Awaitable, Callable

from paraphrase_me.domain.paraphrasing.errors import (
    OutputValidationError,
    ParaphrasingError,
    ProviderRateLimitError,
    ProviderResponseError,
    ProviderTimeoutError,
    ProviderUnavailableError,
)
from paraphrase_me.domain.paraphrasing.models import (
    ParaphraseRequest,
    ParaphraseResponse,
)
from paraphrase_me.domain.paraphrasing.ports import TextProvider

from .input_validation import validate_input
from .output_validation import validate_output
from .prompts import PromptBuilder
from .usage import UsageTracker

_RETRYABLE_ERRORS = (
    ProviderTimeoutError,
    ProviderRateLimitError,
    ProviderUnavailableError,
    TimeoutError,
)


class ParaphrasingService:
    def __init__(
        self,
        provider: TextProvider,
        *,
        usage: UsageTracker | None = None,
        prompts: PromptBuilder | None = None,
        max_input_chars: int = 8000,
        max_retries: int = 2,
        retry_delay_seconds: float = 0.5,
        sleep: Callable[[float], Awaitable[None]] = asyncio.sleep,
    ) -> None:
        self.provider = provider
        self.usage = usage or UsageTracker()
        self.prompts = prompts or PromptBuilder()
        self.max_input_chars = max_input_chars
        self.max_retries = max(0, max_retries)
        self.retry_delay_seconds = max(0.0, retry_delay_seconds)
        self.sleep = sleep

    async def paraphrase(self, request: ParaphraseRequest) -> ParaphraseResponse:
        validate_input(request, self.max_input_chars)
        provider_request = self.prompts.build(request)

        for attempt in range(self.max_retries + 1):
            self.usage.record_attempt(self.provider.name)
            try:
                response = await self.provider.generate(provider_request)
                check = validate_output(response.text, request.text)

                if not check.is_valid:
                    raise OutputValidationError(
                        check.reason or "The result could not be verified."
                    )

                self.usage.record_success(self.provider.name, response.usage)
                return ParaphraseResponse(
                    text=response.text.strip(),
                    mode=request.mode,
                    strength=request.strength,
                    provider=self.provider.name,
                    model=response.model,
                    usage=response.usage,
                    warnings=check.warnings,
                )
            except _RETRYABLE_ERRORS:
                self.usage.record_failure(self.provider.name)
                if attempt >= self.max_retries:
                    raise
                self.usage.record_retry(self.provider.name)
                await self._backoff(attempt)
            except ParaphrasingError:
                self.usage.record_failure(self.provider.name)
                raise
            except Exception as exc:
                self.usage.record_failure(self.provider.name)
                raise ProviderResponseError(
                    "The writing service returned an unexpected response."
                ) from exc

        raise ProviderResponseError("The writing service could not complete the request.")

    async def _backoff(self, attempt: int) -> None:
        if self.retry_delay_seconds > 0:
            await self.sleep(self.retry_delay_seconds * (2**attempt))
