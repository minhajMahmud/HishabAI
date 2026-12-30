"""In-process sliding-window limiter for credential endpoints.
shortcut: per-process memory; with several workers or hosts move this to Redis or the reverse proxy."""
import threading
import time
from collections import defaultdict, deque

from app.core.errors import AppError


class RateLimiter:
    def __init__(self, limit: int, window_seconds: int):
        self.limit = limit
        self.window = window_seconds
        self._hits: dict[str, deque[float]] = defaultdict(deque)
        self._lock = threading.Lock()

    def check(self, key: str) -> None:
        now = time.monotonic()
        with self._lock:
            hits = self._hits[key]
            while hits and now - hits[0] > self.window:
                hits.popleft()
            if len(hits) >= self.limit:
                raise AppError("ERR-API-429", 429)
            hits.append(now)

    def reset(self) -> None:
        with self._lock:
            self._hits.clear()


login_limiter = RateLimiter(limit=10, window_seconds=300)
reset_limiter = RateLimiter(limit=5, window_seconds=900)
# Per shop: one AI upload can hold a server model for minutes, so one shop must not starve the others.
ai_limiter = RateLimiter(limit=30, window_seconds=600)
