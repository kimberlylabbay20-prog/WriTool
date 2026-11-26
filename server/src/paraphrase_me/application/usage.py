from dataclasses import dataclass
from threading import Lock

from paraphrase_me.domain.paraphrasing.models import Usage


@dataclass
class _Counters:
    attempts: int = 0
    successes: int = 0
    failures: int = 0
    retries: int = 0
    prompt_tokens: int = 0
    completion_tokens: int = 0


class UsageTracker:
    def __init__(self) -> None:
        self._lock = Lock()
        self._total = _Counters()
        self._by_provider: dict[str, _Counters] = {}

    def _counters(self, provider: str) -> _Counters:
        return self._by_provider.setdefault(provider, _Counters())

    def record_attempt(self, provider: str) -> None:
        with self._lock:
            self._total.attempts += 1
            self._counters(provider).attempts += 1

    def record_success(self, provider: str, usage: Usage) -> None:
        with self._lock:
            self._total.successes += 1
            self._total.prompt_tokens += usage.prompt_tokens
            self._total.completion_tokens += usage.completion_tokens
            counters = self._counters(provider)
            counters.successes += 1
            counters.prompt_tokens += usage.prompt_tokens
            counters.completion_tokens += usage.completion_tokens

    def record_failure(self, provider: str) -> None:
        with self._lock:
            self._total.failures += 1
            self._counters(provider).failures += 1

    def record_retry(self, provider: str) -> None:
        with self._lock:
            self._total.retries += 1
            self._counters(provider).retries += 1

    def reset(self) -> None:
        with self._lock:
            self._total = _Counters()
            self._by_provider.clear()

    def snapshot(self) -> dict[str, object]:
        with self._lock:
            return {
                "requests": self._total.attempts,
                "successes": self._total.successes,
                "failures": self._total.failures,
                "retries": self._total.retries,
                "prompt_tokens": self._total.prompt_tokens,
                "completion_tokens": self._total.completion_tokens,
                "total_tokens": self._total.prompt_tokens + self._total.completion_tokens,
                "by_provider": {
                    name: {
                        "requests": counters.attempts,
                        "successes": counters.successes,
                        "failures": counters.failures,
                        "retries": counters.retries,
                        "prompt_tokens": counters.prompt_tokens,
                        "completion_tokens": counters.completion_tokens,
                        "total_tokens": counters.prompt_tokens + counters.completion_tokens,
                    }
                    for name, counters in self._by_provider.items()
                },
            }
