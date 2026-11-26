from collections import defaultdict, deque
from time import monotonic

from paraphrase_me.core.errors import RateLimitError


class RateLimiter:
    def __init__(self) -> None:
        self._events: dict[tuple[str, ...], deque[float]] = defaultdict(deque)

    def hit(self, key: tuple[str, ...], limit: int, window_seconds: int) -> None:
        now = monotonic()
        events = self._events[key]
        while events and now - events[0] >= window_seconds:
            events.popleft()
        if len(events) >= limit:
            raise RateLimitError("Too many attempts. Please try again shortly.")
        events.append(now)

    def clear(self) -> None:
        self._events.clear()
