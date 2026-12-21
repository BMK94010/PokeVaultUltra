from __future__ import annotations

import logging
from pathlib import Path
from typing import Optional

from app.config import Settings
from app.models import PushCardRequest
from app.push.ws_manager import RegisteredDevice

logger = logging.getLogger("kards.apns")


class APNsClient:
    """Thin wrapper around aioapns (.p8 JWT) with safe no-op fallback when unconfigured."""

    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self._client = None

    @property
    def is_configured(self) -> bool:
        return bool(
            self.settings.apns_key_path
            and self.settings.apns_key_id
            and self.settings.apns_team_id
            and Path(self.settings.apns_key_path).exists()
        )

    def _ensure_client(self) -> Optional[object]:
        if not self.is_configured:
            return None
        if self._client is None:
            try:
                from aioapns import APNs

                self._client = APNs(
                    key=self.settings.apns_key_path,
                    key_id=self.settings.apns_key_id,
                    team_id=self.settings.apns_team_id,
                    topic=self.settings.apns_bundle_id,
                    use_sandbox=self.settings.apns_use_sandbox,
                )
            except Exception as exc:
                logger.warning("APNs client init failed: %s", exc)
                return None
        return self._client

    async def send_card_push(self, device: RegisteredDevice, req: PushCardRequest) -> bool:
        client = self._ensure_client()
        if client is None:
            logger.info(
                "APNs unconfigured; skipping push for device=%s job_id=%s",
                device.device_id,
                req.job_id,
            )
            return False

        try:
            from aioapns import NotificationRequest, PushType

            price = req.card.market_prices.cardmarket_trend_eur
            aps_alert = {
                "title": f"KARDS · {req.card.name}",
                "subtitle": f"{req.card.set_name} ({req.card.number})",
                "body": f"Cote {price:.2f} € · Confiance {int(req.confidence * 100)}%",
            }
            message = {
                "aps": {
                    "alert": aps_alert,
                    "sound": "default",
                    "mutable-content": 1,
                },
                "job_id": req.job_id,
                "image_url": req.card.image_url,
                "price_eur": price,
                "session_category": req.session_category.value,
            }
            notif = NotificationRequest(
                device_token=device.apns_token,
                message=message,
                push_type=PushType.ALERT,
            )
            res = await client.send_notification(notif)
            return bool(getattr(res, "is_successful", False))
        except Exception as exc:
            logger.warning("APNs send failed for device=%s: %s", device.device_id, exc)
            return False
