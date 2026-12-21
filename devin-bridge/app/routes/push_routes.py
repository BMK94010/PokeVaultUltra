from __future__ import annotations

import logging
from fastapi import APIRouter, Depends

from app.config import Settings, get_settings
from app.models import PushCardRequest, build_card_ready_event
from app.push.apns_client import APNsClient
from app.push.ws_manager import ws_manager
from app.security.rate_limit import enforce_rate_limit

logger = logging.getLogger("kards.push")
router = APIRouter(prefix="/v1", tags=["push"])


async def deliver_push_card(req: PushCardRequest, settings: Settings) -> dict:
    seq = await ws_manager.next_sequence_id()
    event = build_card_ready_event(req, sequence_id=seq)
    ws_delivered = await ws_manager.broadcast_card_ready(event)

    apns_sent = 0
    if ws_delivered == 0 and req.delivery.show_notification:
        apns = APNsClient(settings)
        for device in ws_manager.registered_devices():
            if await apns.send_card_push(device, req):
                apns_sent += 1

    logger.info(
        "card_ready_dispatched job_id=%s request_id=%s seq=%s ws=%s apns=%s latency_ms=%s",
        req.job_id,
        req.request_id,
        seq,
        ws_delivered,
        apns_sent,
        req.latency_ms,
    )
    return {
        "status": "dispatched",
        "job_id": req.job_id,
        "sequence_id": seq,
        "ws_delivered": ws_delivered,
        "apns_delivered": apns_sent,
        "event": event.model_dump(mode="json"),
    }


@router.post("/push/card")
async def push_card(
    req: PushCardRequest,
    _api_key: str = Depends(enforce_rate_limit),
    settings: Settings = Depends(get_settings),
) -> dict:
    return await deliver_push_card(req, settings)


@router.post("/webhooks/devin-result")
async def devin_result_webhook(
    req: PushCardRequest,
    _api_key: str = Depends(enforce_rate_limit),
    settings: Settings = Depends(get_settings),
) -> dict:
    return await deliver_push_card(req, settings)
