from __future__ import annotations

import json
import time

from fastapi.testclient import TestClient

from app.config import get_settings
from app.main import create_app
from app.push.ws_manager import ws_manager
from app.security.auth import compute_hmac_signature
from app.security.rate_limit import configure_rate_limiter


def _sample_push_payload(job_id: str = "krd_test_1") -> dict:
    return {
        "job_id": job_id,
        "request_id": "req_test_1",
        "source": "devin_turbo_search",
        "session_category": "cards_kr",
        "latency_ms": 120,
        "confidence": 0.98,
        "card": {
            "id": "sv3pt5-199",
            "name": "Dracaufeu ex",
            "set_name": "Écarlate et Violet - 151",
            "number": "199/165",
            "rarity": "Special Illustration Rare",
            "language": "FR",
            "image_url": "https://assets.tcgdex.net/fr/sv/sv03.5/199/high.webp",
            "market_prices": {
                "cardmarket_trend_eur": 145.50,
                "cardmarket_low_eur": 120.00,
                "currency": "EUR",
            },
        },
    }


def test_missing_and_invalid_api_key_returns_401():
    app = create_app()
    with TestClient(app) as client:
        r1 = client.post("/v1/push/card", json=_sample_push_payload())
        assert r1.status_code == 401
        assert r1.json()["error"]["code"] == "INVALID_API_KEY"

        r2 = client.post(
            "/v1/push/card",
            json=_sample_push_payload(),
            headers={"X-API-Key": "pk_live_wrong"},
        )
        assert r2.status_code == 401


def test_register_device_and_websocket_card_ready_and_sync_missed():
    settings = get_settings()
    api_key = settings.bridge_api_key
    configure_rate_limiter(None, 60)
    app = create_app()

    with TestClient(app) as client:
        reg = client.post(
            "/v1/devices/register",
            json={
                "device_id": "iphone-16-pro-main",
                "apns_token": "a1b2c3d4e5f6a1b2c3d4",
                "environment": "production",
                "app_version": "17.0.0",
            },
            headers={"X-API-Key": api_key},
        )
        assert reg.status_code == 200
        assert reg.json()["status"] == "registered"

        # Live WebSocket receives CARD_READY immediately
        with client.websocket_connect(f"/v1/stream?api_key={api_key}") as ws:
            hello = json.loads(ws.receive_text())
            assert hello["event"] == "CONNECTED"
            start_seq = hello["sequence_id"]

            res = client.post(
                "/v1/push/card",
                json=_sample_push_payload("krd_ws_live_1"),
                headers={"X-API-Key": api_key},
            )
            assert res.status_code == 200
            assert res.json()["ws_delivered"] == 1

            ev = json.loads(ws.receive_text())
            assert ev["event"] == "CARD_READY"
            assert ev["sequence_id"] == start_seq + 1
            assert ev["payload"]["job_id"] == "krd_ws_live_1"
            assert ev["payload"]["card"]["price_eur"] == 145.50

        # Push another card while disconnected, then reconnect and SYNC_MISSED
        missed_res = client.post(
            "/v1/webhooks/devin-result",
            json=_sample_push_payload("krd_ws_missed_2"),
            headers={"X-API-Key": api_key},
        )
        assert missed_res.status_code == 200
        assert missed_res.json()["ws_delivered"] == 0

        with client.websocket_connect(f"/v1/stream?api_key={api_key}") as ws:
            _ = json.loads(ws.receive_text())
            ws.send_text(json.dumps({"action": "SYNC_MISSED", "last_sequence_id": start_seq + 1}))
            replayed = json.loads(ws.receive_text())
            assert replayed["event"] == "CARD_READY"
            assert replayed["payload"]["job_id"] == "krd_ws_missed_2"


def test_hmac_verification_and_rate_limit():
    settings = get_settings()
    orig_secret = settings.bridge_hmac_secret
    orig_req = settings.bridge_require_hmac
    orig_limit = settings.bridge_rate_limit_per_min
    try:
        settings.bridge_hmac_secret = "super_test_hmac_secret"
        settings.bridge_require_hmac = True
        settings.bridge_rate_limit_per_min = 60
        configure_rate_limiter(None, 60)
        app = create_app()

        body = json.dumps(_sample_push_payload("krd_hmac_1")).encode("utf-8")
        ts = str(int(time.time()))
        sig = compute_hmac_signature(settings.bridge_hmac_secret, ts, body)

        with TestClient(app) as client:
            bad = client.post(
                "/v1/push/card",
                content=body,
                headers={
                    "Content-Type": "application/json",
                    "X-API-Key": settings.bridge_api_key,
                    "X-Timestamp": ts,
                    "X-Signature": "deadbeef",
                },
            )
            assert bad.status_code == 401

            good = client.post(
                "/v1/push/card",
                content=body,
                headers={
                    "Content-Type": "application/json",
                    "X-API-Key": settings.bridge_api_key,
                    "X-Timestamp": ts,
                    "X-Signature": sig,
                },
            )
            assert good.status_code == 200

            # Trigger rate limit with tiny capacity
            settings.bridge_require_hmac = False
            settings.bridge_rate_limit_per_min = 2
            configure_rate_limiter(None, 2)
            assert client.get("/v1/ping", headers={"X-API-Key": settings.bridge_api_key}).status_code == 200
            assert client.get("/v1/ping", headers={"X-API-Key": settings.bridge_api_key}).status_code == 200
            limited = client.get("/v1/ping", headers={"X-API-Key": settings.bridge_api_key})
            assert limited.status_code == 429
            assert limited.json()["error"]["code"] == "RATE_LIMITED"
    finally:
        settings.bridge_hmac_secret = orig_secret
        settings.bridge_require_hmac = orig_req
        settings.bridge_rate_limit_per_min = orig_limit
        configure_rate_limiter(None, orig_limit)
