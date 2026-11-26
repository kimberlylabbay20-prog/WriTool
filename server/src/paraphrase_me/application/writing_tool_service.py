import asyncio
from collections.abc import Awaitable, Callable

from paraphrase_me.application.output_validation import find_protected_tokens
from paraphrase_me.application.text_comparison import compare_texts
from paraphrase_me.application.usage import UsageTracker
from paraphrase_me.application.writing_tool_output import parse_tool_output
from paraphrase_me.application.writing_tool_prompts import WritingToolPromptBuilder
from paraphrase_me.domain.paraphrasing.errors import (
    ProviderRateLimitError,
    ProviderResponseError,
    ProviderTimeoutError,
    ProviderUnavailableError,
)
from paraphrase_me.domain.paraphrasing.ports import TextProvider
from paraphrase_me.domain.writing_tools.errors import ToolInputError, ToolOutputError
from paraphrase_me.domain.writing_tools.models import (
    ComparisonResult,
    GrammarResult,
    SummaryResult,
    ToneResult,
    ToolRequest,
    ToolResponse,
    ToolResult,
    VocabularyResult,
    WritingTool,
)

_RETRYABLE_ERRORS = (
    ProviderTimeoutError,
    ProviderRateLimitError,
    ProviderUnavailableError,
    TimeoutError,
)
_MAX_WORDS = 1200


def validate_tool_input(request: ToolRequest, max_chars: int = 8000) -> None:
    text = request.text.strip()
    if not text:
        raise ToolInputError("Enter some text before using a writing tool.")
    if len(text) > max_chars:
        raise ToolInputError(f"Text must be {max_chars} characters or fewer.")
    if len(text.split()) > _MAX_WORDS:
        raise ToolInputError(f"Text must be {_MAX_WORDS} words or fewer.")
    if any(ord(char) < 32 and char not in "\n\r\t" for char in text):
        raise ToolInputError("Text contains unsupported control characters.")

    if request.tool is WritingTool.SENTENCE_REWRITING and request.sentence.strip():
        sentence = request.sentence.strip()
        if len(sentence) > max_chars or sentence not in text:
            raise ToolInputError("Choose a sentence from the original text.")


def _check_result(request: ToolRequest, result: ToolResult) -> tuple[str, ...]:
    source = request.text.strip()
    warnings: list[str] = []

    if isinstance(result, SummaryResult):
        for label, value in (("short summary", result.short), ("detailed summary", result.detailed)):
            if not value or len(value) > len(source) + 200:
                raise ToolOutputError(f"The {label} could not be verified.")
        for item in (*result.main_ideas, *result.key_points):
            if not item:
                raise ToolOutputError("The result contained an empty summary item.")
        candidates = (result.short, result.detailed, *result.main_ideas, *result.key_points)
    elif isinstance(result, GrammarResult):
        candidates = (result.corrected_text,)
        if not result.corrected_text:
            raise ToolOutputError("The corrected text was empty.")
        if not result.issues and result.corrected_text == source:
            warnings.append("No grammar issues were found in this passage.")
    elif isinstance(result, VocabularyResult):
        candidates = (result.text,)
        if not result.text:
            raise ToolOutputError("The revised text was empty.")
        if not result.suggestions and result.text == source:
            warnings.append("No vocabulary changes were suggested for this passage.")
    elif isinstance(result, ToneResult):
        candidates = (result.text,)
        if not result.text:
            raise ToolOutputError("The revised text was empty.")
    else:
        candidates = result.alternatives
        if len(candidates) < 2 or any(not option for option in candidates):
            raise ToolOutputError("The alternative sentences could not be verified.")

    source_tokens = find_protected_tokens(source)
    for candidate in candidates:
        if find_protected_tokens(candidate) - source_tokens:
            raise ToolOutputError("The result introduced details that were not in the source.")

    if isinstance(result, (GrammarResult, VocabularyResult, ToneResult)):
        text = result.corrected_text if isinstance(result, GrammarResult) else result.text
        if len(text) > len(source) * 2 + 200:
            raise ToolOutputError("The result was much longer than the source.")
        if source and len(text) < len(source) * 0.4:
            warnings.append("The result is much shorter than the source; review it carefully.")

    return tuple(warnings)


class WritingToolService:
    def __init__(
        self,
        provider: TextProvider,
        *,
        usage: UsageTracker | None = None,
        prompts: WritingToolPromptBuilder | None = None,
        max_input_chars: int = 8000,
        max_retries: int = 2,
        retry_delay_seconds: float = 0.5,
        sleep: Callable[[float], Awaitable[None]] = asyncio.sleep,
    ) -> None:
        self.provider = provider
        self.usage = usage or UsageTracker()
        self.prompts = prompts or WritingToolPromptBuilder()
        self.max_input_chars = max_input_chars
        self.max_retries = max(0, max_retries)
        self.retry_delay_seconds = max(0.0, retry_delay_seconds)
        self.sleep = sleep

    async def run(self, request: ToolRequest) -> ToolResponse:
        validate_tool_input(request, self.max_input_chars)
        provider_request = self.prompts.build(request)

        for attempt in range(self.max_retries + 1):
            self.usage.record_attempt(self.provider.name)
            try:
                response = await self.provider.generate(provider_request)
                result = parse_tool_output(request, response.text)
                warnings = _check_result(request, result)
                self.usage.record_success(self.provider.name, response.usage)
                return ToolResponse(
                    tool=request.tool,
                    result=result,
                    provider=self.provider.name,
                    model=response.model,
                    usage=response.usage,
                    warnings=warnings,
                )
            except ToolOutputError as exc:
                self.usage.record_failure(self.provider.name)
                if attempt >= self.max_retries:
                    raise
                self.usage.record_retry(self.provider.name)
                provider_request = provider_request.with_hint(exc.message)
                await self._backoff(attempt)
            except _RETRYABLE_ERRORS:
                self.usage.record_failure(self.provider.name)
                if attempt >= self.max_retries:
                    raise
                self.usage.record_retry(self.provider.name)
                await self._backoff(attempt)
            except ToolInputError:
                self.usage.record_failure(self.provider.name)
                raise
            except Exception as exc:
                self.usage.record_failure(self.provider.name)
                raise ProviderResponseError(
                    "The writing service returned an unexpected response."
                ) from exc

        raise ProviderResponseError("The writing service could not complete the request.")

    def compare(self, original: str, revised: str) -> ComparisonResult:
        if not original.strip() or not revised.strip():
            raise ToolInputError("Enter both versions before comparing them.")
        if len(original) > self.max_input_chars or len(revised) > self.max_input_chars:
            raise ToolInputError(f"Text must be {self.max_input_chars} characters or fewer.")
        return compare_texts(original, revised)

    async def _backoff(self, attempt: int) -> None:
        if self.retry_delay_seconds > 0:
            await self.sleep(self.retry_delay_seconds * (2**attempt))
