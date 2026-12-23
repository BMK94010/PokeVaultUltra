from __future__ import annotations

import time
from typing import Optional, Protocol

from fastapi import Depends, HTTPException, status

from app.config import Settings, get_settings
from app.models import error_response
from app.security.auth import require_api_auth


class AsyncRateLimitRedis(Protocol):
    async def incr(self, name: str) -> int: ...
    async def expire(self, name: str, time: int) -> object: ...
    async def ttl(self, name: str) -> int: ...


class TokenBucketRateLimiter:
    """Token bucket rate limiter backed by Redis with automatic in-memory fallback."""

    def __init__(self, redis_client: Optional[AsyncRateLimitRedis] = None, capacity: int = 60, window_seconds: int = 60) -> None:
        self.redis = redis_client
        self.capacity = capacity
        self.refill_rate = capacity / float(window_seconds)
        self._buckets: dict[str, tuple[float, float]] = {}

    async def allow(self, key: str) -> tuple[bool, int]:
        now = time.monotonic()
        if self.redis is not None:
            try:
                redis_key = f"ratelimit:{key}:{int(time.time() // 60)}"
                count = await self.redis.incr(redis_key)
                if count == 1:
                    await self.redis.expire(redis_key, 65)
                if count > self.capacity:
                    ttl = await self.redis.ttl(redis_key)
                    return False, max(1, int(ttl or 5))
                return True, 0
            except Exception:
                pass

        tokens, last_ts = self._buckets.get(key, (float(self.capacity), now))
        elapsed = max(0.0, now - last_ts)
        tokens = min(float(self.capacity), tokens + elapsed * self.refill_rate)
        if tokens < 1.0:
            retry_after = max(1, int((1.0 - tokens) / self.refill_rate) + 1)
            self._buckets[key] = (tokens, now)
            return False, retry_after

        self._buckets[key] = (tokens - 1.0, now)
        return True, 0


_rate_limiter = TokenBucketRateLimiter()


def configure_rate_limiter(redis_client: Optional[AsyncRateLimitRedis], capacity: int) -> None:
    global _rate_limiter
    _rate_limiter = TokenBucketRateLimiter(redis_client=redis_client, capacity=capacity)


def get_rate_limiter() -> TokenBucketRateLimiter:
    return _rate_limiter


async def enforce_rate_limit(
    api_key: str = Depends(require_api_auth),
    settings: Settings = Depends(get_settings),
) -> str:
    limiter = get_rate_limiter()
    limiter.capacity = settings.bridge_rate_limit_per_min
    limiter.refill_rate = settings.bridge_rate_limit_per_min / 60.0
    allowed, retry_after = await limiter.allow(api_key)
    if not allowed:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail=error_response(
                "RATE_LIMITED",
                f"Rate limit exceeded ({settings.bridge_rate_limit_per_min} req/min).",
                retry_after_seconds=retry_after,
            ),
            headers={"Retry-After": str(retry_after)},
        )
    return api_key
