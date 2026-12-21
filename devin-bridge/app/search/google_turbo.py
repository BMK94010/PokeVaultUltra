from __future__ import annotations

import re
import time
from typing import Optional
import httpx

from app.config import Settings
from app.models import CardLinks, MarketPrices, PushCardBody
from app.search.tcg_api_client import BranchResult


class GoogleTurboClient:
    """Branch 2: Fast SERP API lookup (no headless browser) with circuit breaker on 429 / >1.5s."""

    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self._circuit_open_until: float = 0.0

    def is_circuit_open(self) -> bool:
        return time.monotonic() < self._circuit_open_until

    def build_surgical_query(self, ocr_name: str, ocr_number: str) -> str:
        parts = ["site:pokecardex.com OR site:cardmarket.com"]
        if ocr_name.strip():
            parts.append(f'"{ocr_name.strip()}"')
        if ocr_number.strip():
            parts.append(f'"{ocr_number.strip()}"')
        return " ".join(parts)

    async def search(
        self,
        ocr_name: str,
        ocr_number: str,
        language_hint: str = "FR",
    ) -> Optional[BranchResult]:
        if not self.settings.serper_api_key or self.is_circuit_open():
            return None

        query = self.build_surgical_query(ocr_name, ocr_number)
        t0 = time.monotonic()
        try:
            async with httpx.AsyncClient(http2=True, timeout=1.4) as client:
                resp = await client.post(
                    "https://google.serper.dev/search",
                    headers={
                        "X-API-KEY": self.settings.serper_api_key,
                        "Content-Type": "application/json",
                    },
                    json={"q": query, "gl": "fr", "hl": "fr", "num": 3},
                )
                elapsed = time.monotonic() - t0
                if resp.status_code == 429 or elapsed > 1.5:
                    self._circuit_open_until = time.monotonic() + 30.0
                    return None
                if resp.status_code != 200:
                    return None

                organic = resp.json().get("organic", [])
                if not organic:
                    return None
                first = organic[0]
                title = str(first.get("title", ocr_name))
                snippet = str(first.get("snippet", ""))
                link = first.get("link")
                price_match = re.search(r"(\d+(?:[.,]\d{1,2})?)\s*€", snippet)
                price = float(price_match.group(1).replace(",", ".")) if price_match else 0.0

                return BranchResult(
                    branch="google_serper_turbo",
                    confidence=0.90,
                    card=PushCardBody(
                        id=f"serp-{abs(hash(title)) % 1000000}",
                        name=ocr_name or title.split("-")[0].strip(),
                        set_name="Google SERP",
                        number=ocr_number,
                        rarity="Card",
                        language=language_hint.upper(),
                        market_prices=MarketPrices(cardmarket_trend_eur=price),
                        links=CardLinks(google_source=link),
                    ),
                )
        except Exception:
            self._circuit_open_until = time.monotonic() + 15.0
            return None
