"""單一行程內的滑動視窗限流。

目前部署是一個 uvicorn 行程，放在記憶體就足夠，不必為此多養一個 Redis。
若日後改成多個行程或多台主機，每個行程會各自計數，屆時需換成共用儲存。
"""

import math
import time
from collections import deque
from collections.abc import Callable
from threading import Lock

from app.core.errors import TooManyRequests


class SlidingWindowLimiter:
    def __init__(self, clock: Callable[[], float] = time.monotonic, max_keys: int = 20_000) -> None:
        self._clock = clock
        self._max_keys = max_keys
        self._lock = Lock()
        self._hits: dict[str, tuple[deque[float], float]] = {}

    def hit(self, key: str, *, limit: int, window: float) -> int | None:
        """記錄一次請求；允許時回傳 None，超量時回傳需等待的秒數。"""
        now = self._clock()
        with self._lock:
            timestamps, _ = self._hits.get(key, (deque(), 0.0))
            while timestamps and timestamps[0] <= now - window:
                timestamps.popleft()
            if len(timestamps) >= limit:
                return math.ceil(timestamps[0] + window - now)
            timestamps.append(now)
            self._hits[key] = (timestamps, now + window)
            if len(self._hits) > self._max_keys:
                self._evict(now)
            return None

    def check(self, key: str, *, limit: int, window: float, message: str) -> None:
        retry_after = self.hit(key, limit=limit, window=window)
        if retry_after is not None:
            raise TooManyRequests(message, retry_after=retry_after)

    def reset(self) -> None:
        with self._lock:
            self._hits.clear()

    def _evict(self, now: float) -> None:
        self._hits = {key: hit for key, hit in self._hits.items() if hit[1] > now}
        # 全部都還在視窗內時，從最久沒出現的開始丟，避免記憶體被大量不同來源撐爆。
        overflow = len(self._hits) - self._max_keys
        if overflow > 0:
            for key in sorted(self._hits, key=lambda k: self._hits[k][1])[:overflow]:
                del self._hits[key]


limiter = SlidingWindowLimiter()
