import re
from typing import Any

import httpx

from paraphrase_me.domain.paraphrasing.errors import (
    ProviderAuthError,
    ProviderRateLimitError,
    ProviderResponseError,
    ProviderTimeoutError,
    ProviderUnavailableError,
)
from paraphrase_me.domain.paraphrasing.models import (
    ProviderRequest,
    ProviderResponse,
    Usage,
)


def _strip_fences(text: str) -> str:
    without_reasoning = re.sub(r"<think>.*?</think>", "", text, flags=re.DOTALL | re.IGNORECASE)
    lines = without_reasoning.strip().splitlines()
    if lines and lines[0].lstrip().startswith("```"):
        lines = lines[1:]
    if lines and lines[-1].lstrip().startswith("```"):
        lines = lines[:-1]
    return "\n".join(lines).strip()


def _extract_text(payload: dict[str, Any]) -> str:
    choices = payload.get("choices")
    if isinstance(choices, list) and choices:
        first = choices[0]
        if isinstance(first, dict):
            message = first.get("message")
            if isinstance(message, dict):
                content = message.get("content")
                if isinstance(content, str) and content.strip():
                    return _strip_fences(content)
                if isinstance(content, list):
                    parts = [
                        str(part.get("text", ""))
                        for part in content
                        if isinstance(part, dict) and part.get("text")
                    ]
                    if parts:
                        return _strip_fences("".join(parts))
            if isinstance(first.get("text"), str) and first["text"].strip():
                return _strip_fences(first["text"])
    if isinstance(payload.get("text"), str) and payload["text"].strip():
        return _strip_fences(payload["text"])
    raise ProviderResponseError("The writing service returned no rewritten text.")


def _to_count(value: Any) -> int:
    try:
        count = int(value)
    except (TypeError, ValueError):
        return 0
    return max(0, count)


def _extract_usage(payload: dict[str, Any]) -> Usage:
    data = payload.get("usage")
    if not isinstance(data, dict):
        return Usage()
    prompt_tokens = _to_count(data.get("prompt_tokens"))
    completion_tokens = _to_count(data.get("completion_tokens"))
    reported_total = _to_count(data.get("total_tokens"))
    return Usage(
        prompt_tokens=prompt_tokens,
        completion_tokens=completion_tokens,
        total_tokens=reported_total or prompt_tokens + completion_tokens,
    )


class OpenAICompatibleProvider:
    name = "openai_compatible"

    def __init__(
        self,
        *,
        base_url: str,
        api_key: str,
        model: str,
        timeout_seconds: float = 20.0,
        client: httpx.AsyncClient | None = None,
        reasoning_effort: str | None = None,
        include_reasoning: bool | None = None,
        use_completion_tokens_key: bool = False,
    ) -> None:
        self.base_url = base_url.rstrip("/")
        self.api_key = api_key
        self.model = model
        self.timeout_seconds = timeout_seconds
        self._client = client
        self.reasoning_effort = reasoning_effort
        self.include_reasoning = include_reasoning
        self.use_completion_tokens_key = use_completion_tokens_key

    async def generate(self, request: ProviderRequest) -> ProviderResponse:
        url = self.base_url
        if not url.endswith("/chat/completions"):
            url = f"{url}/chat/completions"

        messages: list[dict[str, str]] = [
            {"role": "system", "content": request.system_prompt},
            {"role": "user", "content": request.user_prompt},
        ]
        if request.retry_hint:
            messages.append(
                {"role": "user", "content": f"Revision note: {request.retry_hint}"}
            )

        payload: dict[str, Any] = {
            "model": self.model,
            "messages": messages,
            "temperature": request.temperature,
        }
        token_key = "max_completion_tokens" if self.use_completion_tokens_key else "max_tokens"
        payload[token_key] = request.max_output_tokens
        if self.reasoning_effort:
            payload["reasoning_effort"] = self.reasoning_effort
        if self.include_reasoning is not None:
            payload["include_reasoning"] = self.include_reasoning

        headers: dict[str, str] = {}
        if self.api_key:
            headers["Authorization"] = f"Bearer {self.api_key}"

        response = await self._post(url, payload, headers)
        self._raise_for_status(response.status_code)

        try:
            body = response.json()
        except ValueError as exc:
            raise ProviderResponseError(
                "The writing service returned an unreadable response."
            ) from exc
        if not isinstance(body, dict):
            raise ProviderResponseError("The writing service returned an unexpected payload.")

        text = _extract_text(body)
        return ProviderResponse(
            text=text,
            usage=_extract_usage(body),
            model=str(body.get("model") or self.model),
            request_id=str(body.get("id")) if body.get("id") else None,
        )

    async def _post(
        self, url: str, payload: dict[str, Any], headers: dict[str, str]
    ) -> httpx.Response:
        try:
            if self._client is not None:
                return await self._client.post(url, json=payload, headers=headers)
            async with httpx.AsyncClient(timeout=self.timeout_seconds) as client:
                return await client.post(url, json=payload, headers=headers)
        except httpx.TimeoutException as exc:
            raise ProviderTimeoutError("The writing service took too long to respond.") from exc
        except httpx.NetworkError as exc:
            raise ProviderUnavailableError("The writing service is unavailable.") from exc

    def _raise_for_status(self, status_code: int) -> None:
        if 200 <= status_code < 300:
            return
        if status_code in {401, 403}:
            raise ProviderAuthError(
                "The writing service rejected the backend credentials. Check server configuration."
            )
        if status_code in {408, 504}:
            raise ProviderTimeoutError("The writing service took too long to respond.")
        if status_code == 429:
            raise ProviderRateLimitError("The writing service is busy. Try again shortly.")
        if status_code >= 500:
            raise ProviderUnavailableError("The writing service is unavailable.")
        raise ProviderResponseError("The writing service rejected the request.")


class GroqProvider(OpenAICompatibleProvider):
    name = "groq"

    def __init__(
        self,
        *,
        base_url: str,
        api_key: str,
        model: str,
        timeout_seconds: float = 20.0,
        client: httpx.AsyncClient | None = None,
    ) -> None:
        super().__init__(
            base_url=base_url,
            api_key=api_key,
            model=model,
            timeout_seconds=timeout_seconds,
            client=client,
            reasoning_effort="low",
            include_reasoning=False,
            use_completion_tokens_key=True,
        )
