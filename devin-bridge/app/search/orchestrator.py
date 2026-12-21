from __future__ import annotations

import asyncio
import logging
import time
from typing import Any, Optional

from app.config import Settings
from app.models import MarketPrices, PushCardBody, PushCardRequest, TurboSearchRequest
from app.search.cache_service import L2CardCacheService
from app.search.google_turbo import GoogleTurboClient
from app.search.session_router import session_router
from app.search.tcg_api_client import BranchResult, TCGApiClient

logger = logging.getLogger("kards.orchestrator")


class TurboSearchOrchestrator:
    """
    Parallel First-Valid-Wins search pipeline:
      1. L2 Cache (Redis/Mem by OCR & pHash Hamming <= 4) -> < 80 ms
      2. Concurrent Branch 1 (TCG API / Index) + Branch 2 (Google SERP Turbo)
         -> Immediate cancellation as soon as any branch returns confidence >= 0.92
      3. Branch 3 (Devin Vision Fallback) only if best confidence < 0.85
    """

    HIGH_CONFIDENCE_CANCEL_THRESHOLD = 0.92
    FALLBACK_THRESHOLD = 0.85

    def __init__(self, settings: Settings, cache: L2CardCacheService) -> None:
        self.settings = settings
        self.cache = cache
        self.tcg_client = TCGApiClient(settings)
        self.google_client = GoogleTurboClient(settings)

    async def execute(
        self,
        req: TurboSearchRequest,
        allow_network: bool = True,
    ) -> dict[str, Any]:
        t0 = time.perf_counter()
        category = session_router.infer_category(
            ocr_text=f"{req.ocr_name} {req.ocr_raw}",
            language_hint=req.language_hint,
            is_sealed=req.is_sealed,
        )
        route_info = session_router.route(category)

        # 1. L2 Cache lookup
        cached = await self.cache.get(req.ocr_name, req.ocr_number, req.phash)
        if cached is not None:
            latency_ms = int((time.perf_counter() - t0) * 1000)
            logger.info(
                "search_complete job_id=%s request_id=%s cache_status=L2_HIT winning_branch=cache_l2 latency_ms=%d",
                req.job_id,
                req.request_id,
                latency_ms,
            )
            push_req = PushCardRequest(
                job_id=req.job_id,
                request_id=req.request_id,
                source="cache_l2",
                session_category=category,
                latency_ms=latency_ms,
                confidence=float(cached.get("confidence", 0.98)),
                card=PushCardBody(**cached["card"]),
            )
            return {
                "cache_status": "L2_HIT",
                "winning_branch": "cache_l2",
                "latency_ms": latency_ms,
                "route": route_info,
                "push_request": push_req,
            }

        # 2. Speculative parallel execution (First-Valid-Wins with immediate cancellation >= 0.92)
        t_branch1 = asyncio.create_task(
            self.tcg_client.search(
                ocr_name=req.ocr_name,
                ocr_number=req.ocr_number,
                language_hint=req.language_hint,
                allow_network=allow_network,
            )
        )
        t_branch2 = asyncio.create_task(
            self.google_client.search(
                ocr_name=req.ocr_name,
                ocr_number=req.ocr_number,
                language_hint=req.language_hint,
            )
        )

        pending = {t_branch1, t_branch2}
        best: Optional[BranchResult] = None

        while pending:
            done, pending = await asyncio.wait(pending, return_when=asyncio.FIRST_COMPLETED)
            for finished in done:
                try:
                    res = finished.result()
                except Exception:
                    res = None
                if res is not None and (best is None or res.confidence > best.confidence):
                    best = res
                if best is not None and best.confidence >= self.HIGH_CONFIDENCE_CANCEL_THRESHOLD:
                    for p in pending:
                        p.cancel()
                    pending = set()
                    break

        # 3. Branch 3 fallback metadata when confidence < 0.85
        if best is None or best.confidence < self.FALLBACK_THRESHOLD:
            fallback_card = PushCardBody(
                id=f"devin-fallback-{req.job_id}",
                name=req.ocr_name or "Carte à confirmer",
                set_name="Analyse Devin Vision",
                number=req.ocr_number or "—",
                rarity="Unknown",
                language=req.language_hint.upper(),
                market_prices=MarketPrices(cardmarket_trend_eur=0.0),
            )
            best = BranchResult(
                branch="devin_vision_fallback",
                confidence=best.confidence if best else 0.70,
                card=best.card if best else fallback_card,
            )

        latency_ms = int((time.perf_counter() - t0) * 1000)

        # Populate L2 cache for >= 0.85 confidence matches
        if best.confidence >= self.FALLBACK_THRESHOLD:
            await self.cache.set(
                req.ocr_name,
                req.ocr_number,
                req.phash,
                {"confidence": best.confidence, "card": best.card.model_dump(mode="json")},
            )

        logger.info(
            "search_complete job_id=%s request_id=%s cache_status=MISS winning_branch=%s latency_ms=%d",
            req.job_id,
            req.request_id,
            best.branch,
            latency_ms,
        )

        push_req = PushCardRequest(
            job_id=req.job_id,
            request_id=req.request_id,
            source=best.branch,
            session_category=category,
            latency_ms=latency_ms,
            confidence=best.confidence,
            card=best.card,
        )
        return {
            "cache_status": "MISS",
            "winning_branch": best.branch,
            "latency_ms": latency_ms,
            "route": route_info,
            "push_request": push_req,
        }
