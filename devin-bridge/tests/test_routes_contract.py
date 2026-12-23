from __future__ import annotations

from fastapi.testclient import TestClient

from app.config import get_settings
from app.main import create_app
from app.security.rate_limit import configure_rate_limiter


def test_health_and_ping_endpoints():
    configure_rate_limiter(None, 120)
    settings = get_settings()
    app = create_app()
    with TestClient(app) as client:
        health = client.get("/health")
        assert health.status_code == 200
        body = health.json()
        assert body["status"] == "ok"
        assert "service" in body and "version" in body

        ping = client.get("/v1/ping", headers={"X-API-Key": settings.bridge_api_key})
        assert ping.status_code == 200


def test_device_register_and_events_contract():
    configure_rate_limiter(None, 120)
    settings = get_settings()
    headers = {"X-API-Key": settings.bridge_api_key}
    app = create_app()
    with TestClient(app) as client:
        reg = client.post(
            "/v1/devices/register",
            json={"device_id": "iphone-18-pro-test", "apns_token": "tok_test_123", "platform": "ios"},
            headers=headers,
        )
        assert reg.status_code == 200

        events_unauth = client.get("/v1/events?api_key=wrong")
        assert events_unauth.status_code == 401
        assert events_unauth.json()["error"]["code"] == "INVALID_API_KEY"


def test_standardized_error_format_on_unauthorized_routes():
    configure_rate_limiter(None, 120)
    app = create_app()
    with TestClient(app) as client:
        for method, path in [
            ("GET", "/v1/ping"),
            ("GET", "/v1/events"),
            ("POST", "/v1/devices/register"),
            ("POST", "/v1/search/turbo"),
            ("POST", "/v1/queue"),
            ("POST", "/v1/queue/requeue"),
            ("POST", "/v1/push/card"),
        ]:
            resp = client.request(method, path, json={})
            assert resp.status_code in (401, 403, 422), f"{method} {path} -> {resp.status_code}"
            payload = resp.json()
            if resp.status_code in (401, 403):
                assert "error" in payload
                assert "code" in payload["error"] and "message" in payload["error"]
