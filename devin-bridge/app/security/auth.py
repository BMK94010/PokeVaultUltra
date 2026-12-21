from __future__ import annotations

import hashlib
import hmac
import time
from typing import Optional

from fastapi import Depends, Header, HTTPException, Request, status

from app.config import Settings, get_settings
from app.models import error_response


def verify_api_key_value(api_key: Optional[str], settings: Settings) -> bool:
    if not api_key or not settings.bridge_api_key:
        return False
    return hmac.compare_digest(api_key.strip(), settings.bridge_api_key.strip())


def compute_hmac_signature(secret: str, timestamp: str, raw_body: bytes) -> str:
    msg = timestamp.encode("utf-8") + b"." + raw_body
    return hmac.new(secret.encode("utf-8"), msg, hashlib.sha256).hexdigest()


async def require_api_auth(
    request: Request,
    x_api_key: Optional[str] = Header(default=None, alias="X-API-Key"),
    x_timestamp: Optional[str] = Header(default=None, alias="X-Timestamp"),
    x_signature: Optional[str] = Header(default=None, alias="X-Signature"),
    settings: Settings = Depends(get_settings),
) -> str:
    if not verify_api_key_value(x_api_key, settings):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=error_response("INVALID_API_KEY", "Missing or invalid X-API-Key header."),
        )

    # Verify HMAC if required or if client explicitly sent X-Signature and a secret is configured
    must_check_hmac = settings.bridge_require_hmac or (
        bool(settings.bridge_hmac_secret) and x_signature is not None
    )
    if must_check_hmac:
        if not settings.bridge_hmac_secret or not x_timestamp or not x_signature:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail=error_response(
                    "INVALID_SIGNATURE",
                    "Missing X-Timestamp or X-Signature for HMAC verification.",
                ),
            )
        try:
            ts_int = int(x_timestamp)
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail=error_response("INVALID_SIGNATURE", "X-Timestamp must be Unix epoch seconds."),
            ) from exc

        if abs(int(time.time()) - ts_int) > settings.bridge_hmac_tolerance_seconds:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail=error_response("EXPIRED_TIMESTAMP", "Request timestamp outside 60s window."),
            )

        raw_body = await request.body()
        expected = compute_hmac_signature(settings.bridge_hmac_secret, x_timestamp, raw_body)
        if not hmac.compare_digest(expected, x_signature.strip().lower()):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail=error_response("INVALID_SIGNATURE", "HMAC-SHA256 signature mismatch."),
            )

    assert x_api_key is not None
    return x_api_key
