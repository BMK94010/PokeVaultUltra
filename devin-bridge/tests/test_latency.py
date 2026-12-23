from __future__ import annotations

import asyncio
import time
import pytest
from fastapi.testclient import TestClient

from app.config import get_settings
from app.main import create_app
from app.models import TurboSearchRequest
from app.search.cache_service import L2CardCacheService
from app.search.normalizer import hamming_distance_hex
from app.search.orchestrator import TurboSearchOrchestrator
from app.security.rate_limit import configure_rate_limiter


@pytest.mark.asyncio
async def test_l2_cache_hit_and_phash_hamming_under_100ms():
    settings = get_settings()
    cache = L2CardCacheService(redis_client=None)
    orchestrator = TurboSearchOrchestrator(settings=settings, cache=cache)

    # Cold search populates L2 cache
    req1 = TurboSearchRequest(
        job_id="krd_bench_1",
        ocr_name="Dracaufeu ex",
        ocr_number="199/165",
        phash="ff00aa5511223344",
        language_hint="FR",
        push_to_device=False,
    )
    res1 = await orchestrator.execute(req1, allow_network=False)
    assert res1["cache_status"] == "MISS"
    assert res1["push_request"].confidence >= 0.92
    assert res1["latency_ms"] < 1500

    # Second search via exact OCR -> L2_HIT < 100 ms
    req2 = TurboSearchRequest(
        job_id="krd_bench_2",
        ocr_name="Dracaufeu ex",
        ocr_number="199/165",
        language_hint="FR",
        push_to_device=False,
    )
    res2 = await orchestrator.execute(req2, allow_network=False)
    assert res2["cache_status"] == "L2_HIT"
    assert res2["latency_ms"] < 100

    # Third search via slightly perturbed pHash (Hamming distance = 2 <= 4) -> L2_HIT < 100 ms
    perturbed_phash = "ff00aa5511223347"  # 4 -> 7 flips 2 bits (0100 vs 0111)
    assert hamming_distance_hex("ff00aa5511223344", perturbed_phash) == 2
    req3 = TurboSearchRequest(
        job_id="krd_bench_3",
        ocr_name="",
        ocr_number="",
        phash=perturbed_phash,
        language_hint="FR",
        push_to_device=False,
    )
    res3 = await orchestrator.execute(req3, allow_network=False)
    assert res3["cache_status"] == "L2_HIT"
    assert res3["latency_ms"] < 100


@pytest.mark.asyncio
async def test_first_valid_wins_cancels_slow_branch():
    settings = get_settings()
    cache = L2CardCacheService(redis_client=None)
    orchestrator = TurboSearchOrchestrator(settings=settings, cache=cache)

    slow_cancelled = False

    async def slow_google(*_args, **_kwargs):
        nonlocal slow_cancelled
        try:
            await asyncio.sleep(5.0)
            return None
        except asyncio.CancelledError:
            slow_cancelled = True
            raise

    orchestrator.google_client.search = slow_google  # type: ignore[method-assign]

    t0 = time.perf_counter()
    res = await orchestrator.execute(
        TurboSearchRequest(
            job_id="krd_cancel_test",
            ocr_name="Méga-Lucario ex",
            ocr_number="092/063",
            language_hint="JP",
            push_to_device=False,
        ),
        allow_network=False,
    )
    elapsed_ms = (time.perf_counter() - t0) * 1000
    await asyncio.sleep(0.01)
    assert res["winning_branch"] == "tcg_local_index"
    assert elapsed_ms < 250
    assert slow_cancelled is True


def test_turbo_and_requeue_http_routes_and_50_card_benchmark():
    settings = get_settings()
    configure_rate_limiter(None, 200)
    app = create_app()
    cards = [
        ("Dracaufeu ex", "199/165", "FR"),
        ("Méga-Lucario ex", "092/063", "JP"),
        ("Noctali VMAX", "215/203", "FR"),
        ("Pikachu", "173/165", "FR"),
        ("Dracaufeu", "4/102", "FR"),
    ]

    with TestClient(app) as client:
        latencies = []
        for idx in range(50):
            name, num, lang = cards[idx % len(cards)]
            resp = client.post(
                "/v1/search/turbo",
                json={
                    "job_id": f"krd_50_{idx}",
                    "ocr_name": name,
                    "ocr_number": num,
                    "language_hint": lang,
                    "push_to_device": False,
                },
                headers={"X-API-Key": settings.bridge_api_key},
            )
            assert resp.status_code == 200
            body = resp.json()
            latencies.append(body["latency_ms"])

        assert max(latencies) < 1500
        assert sum(latencies) / len(latencies) < 50

        rq = client.post(
            "/v1/queue/requeue",
            json={"job_id": "krd_50_0", "session_category": "cards_jp"},
            headers={"X-API-Key": settings.bridge_api_key},
        )
        assert rq.status_code == 200
        assert rq.json()["status"] == "requeued"
