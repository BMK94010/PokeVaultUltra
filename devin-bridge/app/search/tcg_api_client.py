from __future__ import annotations

from dataclasses import dataclass
from typing import Optional
import httpx

from app.config import Settings
from app.models import CardLinks, MarketPrices, PushCardBody
from app.search.normalizer import normalize_card_number, normalize_text, score_match


@dataclass
class BranchResult:
    branch: str
    confidence: float
    card: PushCardBody


# Fast local seed index for instant offline/benchmark lookups (FR/JP/EN iconic cards)
_LOCAL_SEED_CARDS: list[dict] = [
    {
        "id": "sv03.5-199",
        "name": "Dracaufeu ex",
        "set_name": "Écarlate et Violet - 151",
        "number": "199/165",
        "rarity": "Special Illustration Rare",
        "language": "FR",
        "price_eur": 145.50,
        "image_url": "https://assets.tcgdex.net/fr/sv/sv03.5/199/high.webp",
    },
    {
        "id": "M1L-092",
        "name": "Méga-Lucario ex",
        "set_name": "Mega Brave (JP)",
        "number": "092/063",
        "rarity": "Mega Hyper Rare",
        "language": "JP",
        "price_eur": 225.00,
        "image_url": "https://tcgplayer-cdn.tcgplayer.com/product/647201_in_1000x1000.jpg",
    },
    {
        "id": "swsh7-215",
        "name": "Noctali VMAX",
        "set_name": "Évolution Céleste",
        "number": "215/203",
        "rarity": "Secret Rare",
        "language": "FR",
        "price_eur": 890.00,
        "image_url": "https://assets.tcgdex.net/fr/swsh/swsh7/215/high.webp",
    },
    {
        "id": "sv03.5-173",
        "name": "Pikachu",
        "set_name": "Écarlate et Violet - 151",
        "number": "173/165",
        "rarity": "Illustration Rare",
        "language": "FR",
        "price_eur": 24.90,
        "image_url": "https://assets.tcgdex.net/fr/sv/sv03.5/173/high.webp",
    },
    {
        "id": "base1-4",
        "name": "Dracaufeu",
        "set_name": "Set de Base",
        "number": "4/102",
        "rarity": "Holo Rare",
        "language": "FR",
        "price_eur": 320.00,
        "image_url": "https://assets.tcgdex.net/fr/base/base1/4/high.webp",
    },
]


class TCGApiClient:
    """Branch 1: Fast structured lookup (Local Seed Index + TCGdex API HTTP/2)."""

    def __init__(self, settings: Settings) -> None:
        self.settings = settings

    async def search(
        self,
        ocr_name: str,
        ocr_number: str,
        language_hint: str = "FR",
        allow_network: bool = True,
    ) -> Optional[BranchResult]:
        # 1. Instant local index check (< 2ms)
        best_local: Optional[BranchResult] = None
        for row in _LOCAL_SEED_CARDS:
            conf = score_match(ocr_name, ocr_number, row["name"], row["number"])
            if language_hint.upper() == row["language"].upper():
                conf = min(0.99, conf + 0.03)
            if conf >= 0.75 and (best_local is None or conf > best_local.confidence):
                best_local = BranchResult(
                    branch="tcg_local_index",
                    confidence=conf,
                    card=PushCardBody(
                        id=row["id"],
                        name=row["name"],
                        set_name=row["set_name"],
                        number=row["number"],
                        rarity=row["rarity"],
                        language=row["language"],
                        image_url=row["image_url"],
                        market_prices=MarketPrices(cardmarket_trend_eur=row["price_eur"]),
                        links=CardLinks(
                            cardmarket=f"https://www.cardmarket.com/fr/Pokemon/Products/Search?searchString={row['name']}"
                        ),
                    ),
                )
        if best_local and best_local.confidence >= 0.92:
            return best_local

        if not allow_network or not (ocr_name or ocr_number):
            return best_local

        # 2. Fast TCGdex REST lookup (HTTP/2, 900ms hard timeout)
        lang_path = "fr" if language_hint.upper() == "FR" else "en"
        query_name = normalize_text(ocr_name)
        num_prefix = normalize_card_number(ocr_number).split("/")[0].lstrip("0")
        url = f"https://api.tcgdex.net/v2/{lang_path}/cards"
        params = {}
        if query_name:
            params["name"] = query_name
        if num_prefix:
            params["localId"] = num_prefix

        try:
            async with httpx.AsyncClient(http2=True, timeout=0.9) as client:
                resp = await client.get(url, params=params)
                if resp.status_code != 200:
                    return best_local
                items = resp.json()
                if not isinstance(items, list) or not items:
                    return best_local

                top = items[0]
                cid = str(top.get("id", "tcgdex-unknown"))
                cname = str(top.get("name", ocr_name or "Carte Pokémon"))
                local_id = str(top.get("localId", ocr_number))
                img = top.get("image")
                img_url = f"{img}/high.webp" if img else None
                conf = max(0.86, score_match(ocr_name, ocr_number, cname, local_id))
                return BranchResult(
                    branch="tcgdex_api",
                    confidence=conf,
                    card=PushCardBody(
                        id=cid,
                        name=cname,
                        set_name=cid.split("-")[0].upper(),
                        number=local_id,
                        rarity="Card",
                        language=language_hint.upper(),
                        image_url=img_url,
                        market_prices=MarketPrices(cardmarket_trend_eur=0.0),
                    ),
                )
        except Exception:
            return best_local
