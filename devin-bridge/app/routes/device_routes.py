from __future__ import annotations

import asyncio
import json
import time
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, WebSocket, WebSocketDisconnect, status
from fastapi.responses import StreamingResponse

from app.config import Settings, get_settings
from app.models import DeviceRegisterRequest, error_response
from app.push.ws_manager import ws_manager
from app.security.auth import verify_api_key_value
from app.security.rate_limit import enforce_rate_limit

router = APIRouter(prefix="/v1", tags=["devices"])


@router.get("/ping")
async def ping(_api_key: str = Depends(enforce_rate_limit)) -> dict:
    return {
        "status": "ok",
        "server_time_ms": int(time.time() * 1000),
        "active_ws_connections": ws_manager.active_ws_count,
        "sequence_id": ws_manager.current_sequence_id,
    }


@router.post("/devices/register")
async def register_device(
    req: DeviceRegisterRequest,
    _api_key: str = Depends(enforce_rate_limit),
) -> dict:
    device = ws_manager.register_device(req)
    return {
        "status": "registered",
        "device_id": device.device_id,
        "environment": device.environment,
        "app_version": device.app_version,
    }


@router.websocket("/stream")
async def websocket_stream(
    websocket: WebSocket,
    api_key: Optional[str] = Query(default=None),
    last_sequence_id: int = Query(default=0),
    settings: Settings = Depends(get_settings),
) -> None:
    header_key = websocket.headers.get("x-api-key")
    candidate = header_key or api_key
    if not verify_api_key_value(candidate, settings):
        await websocket.close(code=4401, reason="INVALID_API_KEY")
        return

    await ws_manager.connect(websocket)
    try:
        # Send immediate hello + any missed events if last_sequence_id was provided
        await websocket.send_text(
            json.dumps(
                {
                    "event": "CONNECTED",
                    "sequence_id": ws_manager.current_sequence_id,
                    "server_time_ms": int(time.time() * 1000),
                }
            )
        )
        if last_sequence_id > 0:
            missed = await ws_manager.events_since(last_sequence_id)
            for ev in missed:
                await websocket.send_text(ev.model_dump_json())

        while True:
            raw = await websocket.receive_text()
            try:
                msg = json.loads(raw)
            except json.JSONDecodeError:
                continue

            action = msg.get("action")
            if action == "PING":
                await websocket.send_text(
                    json.dumps({"event": "PONG", "server_time_ms": int(time.time() * 1000)})
                )
            elif action == "SYNC_MISSED":
                since = int(msg.get("last_sequence_id", 0))
                missed = await ws_manager.events_since(since)
                for ev in missed:
                    await websocket.send_text(ev.model_dump_json())
    except WebSocketDisconnect:
        await ws_manager.disconnect(websocket)
    except Exception:
        await ws_manager.disconnect(websocket)


@router.get("/events")
async def sse_events(
    api_key: Optional[str] = Query(default=None),
    last_sequence_id: int = Query(default=0),
    settings: Settings = Depends(get_settings),
) -> StreamingResponse:
    if not verify_api_key_value(api_key, settings):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=error_response("INVALID_API_KEY", "Missing or invalid api_key query param."),
        )

    queue = ws_manager.subscribe_sse()

    async def event_generator():
        try:
            if last_sequence_id > 0:
                for ev in await ws_manager.events_since(last_sequence_id):
                    yield f"id: {ev.sequence_id}\nevent: CARD_READY\ndata: {ev.model_dump_json()}\n\n"
            while True:
                try:
                    data = await asyncio.wait_for(queue.get(), timeout=25.0)
                    yield f"event: CARD_READY\ndata: {data}\n\n"
                except asyncio.TimeoutError:
                    yield ": keep-alive\n\n"
        finally:
            ws_manager.unsubscribe_sse(queue)

    return StreamingResponse(event_generator(), media_type="text/event-stream")
