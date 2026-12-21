from __future__ import annotations

import json
import time
from typing import Any, Optional

from app.search.normalizer import hamming_distance_hex, ocr_cache_key


class L2CardCacheService:
    """L2 Cache backed by Redis (TTL 7 days) with automatic in-memory fallback + pHash Hamming <= 4."""

    def __init__(self, redis_client: Optional[Any] = None, ttl_seconds: int = 7 * 24 * 3600) -> None:
        self.redis = redis_client
        self.ttl_seconds = ttl_seconds
        self._mem_ocr: dict[str, tuple[float, dict[str, Any]]] = {}
        self._mem_phash: dict[str, tuple[float, dict[str, Any]]] = {}

    async def get(self, ocr_name: str, ocr_number: str, phash: str = "") -> Optional[dict[str, Any]]:
        now = time.time()
        key = ocr_cache_key(ocr_name, ocr_number)

        # 1. Exact OCR lookup
        if ocr_name or ocr_number:
            if self.redis is not None:
                try:
                    raw = await self.redis.get(key)
                    if raw:
                        return json.loads(raw)
                except Exception:
                    pass
            entry = self._mem_ocr.get(key)
            if entry and entry[0] > now:
                return entry[1]

        # 2. pHash exact + Hamming <= 4 lookup
        if phash:
            phash_clean = phash.strip().lower()
            if self.redis is not None:
                try:
                    raw = await self.redis.get(f"card:phash:{phash_clean}")
                    if raw:
                        return json.loads(raw)
                except Exception:
                    pass
            if phash_clean in self._mem_phash and self._mem_phash[phash_clean][0] > now:
                return self._mem_phash[phash_clean][1]
            for stored_hash, (exp, payload) in self._mem_phash.items():
                if exp > now and hamming_distance_hex(phash_clean, stored_hash) <= 4:
                    return payload

        return None

    async def set(self, ocr_name: str, ocr_number: str, phash: str, payload: dict[str, Any]) -> None:
        exp = time.time() + self.ttl_seconds
        key = ocr_cache_key(ocr_name, ocr_number)
        serialized = json.dumps(payload)

        if ocr_name or ocr_number:
            self._mem_ocr[key] = (exp, payload)
            if self.redis is not None:
                try:
                    await self.redis.setex(key, self.ttl_seconds, serialized)
                except Exception:
                    pass

        if phash:
            phash_clean = phash.strip().lower()
            self._mem_phash[phash_clean] = (exp, payload)
            if self.redis is not None:
                try:
                    await self.redis.setex(f"card:phash:{phash_clean}", self.ttl_seconds, serialized)
                except Exception:
                    pass

    def clear_memory(self) -> None:
        self._mem_ocr.clear()
        self._mem_phash.clear()
