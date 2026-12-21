from __future__ import annotations

import asyncio
from collections import deque
from dataclasses import dataclass
from typing import Any, Deque, Optional

from fastapi import WebSocket

from app.models import CardReadyEvent, DeviceRegisterRequest


@dataclass
class RegisteredDevice:
    device_id: str
    apns_token: str
    environment: str
    app_version: str


class WebSocketStreamManager:
    """Manages active WebSocket & SSE streams, monotonic sequence_id, and missed-event replay."""

    def __init__(self, max_history: int = 500) -> None:
        self._connections: set[WebSocket] = set()
        self._sse_subscribers: set[asyncio.Queue[str]] = set()
        self._devices: dict[str, RegisteredDevice] = {}
        self._history: Deque[CardReadyEvent] = deque(maxlen=max_history)
        self._sequence_id: int = 0
        self._lock = asyncio.Lock()

    @property
    def active_ws_count(self) -> int:
        return len(self._connections)

    @property
    def current_sequence_id(self) -> int:
        return self._sequence_id

    def register_device(self, req: DeviceRegisterRequest) -> RegisteredDevice:
        device = RegisteredDevice(
            device_id=req.device_id,
            apns_token=req.apns_token,
            environment=req.environment,
            app_version=req.app_version,
        )
        self._devices[req.device_id] = device
        return device

    def registered_devices(self) -> list[RegisteredDevice]:
        return list(self._devices.values())

    async def connect(self, ws: WebSocket) -> None:
        await ws.accept()
        async with self._lock:
            self._connections.add(ws)

    async def disconnect(self, ws: WebSocket) -> None:
        async with self._lock:
            self._connections.discard(ws)

    def subscribe_sse(self) -> asyncio.Queue[str]:
        q: asyncio.Queue[str] = asyncio.Queue(maxsize=100)
        self._sse_subscribers.add(q)
        return q

    def unsubscribe_sse(self, q: asyncio.Queue[str]) -> None:
        self._sse_subscribers.discard(q)

    async def next_sequence_id(self) -> int:
        async with self._lock:
            self._sequence_id += 1
            return self._sequence_id

    async def broadcast_card_ready(self, event: CardReadyEvent) -> int:
        payload_json = event.model_dump_json()
        async with self._lock:
            self._history.append(event)
            sockets = list(self._connections)
            sse_queues = list(self._sse_subscribers)

        delivered = 0
        dead: list[WebSocket] = []
        for ws in sockets:
            try:
                await ws.send_text(payload_json)
                delivered += 1
            except Exception:
                dead.append(ws)

        if dead:
            async with self._lock:
                for ws in dead:
                    self._connections.discard(ws)

        for q in sse_queues:
            try:
                q.put_nowait(payload_json)
            except asyncio.QueueFull:
                pass

        return delivered

    async def events_since(self, last_sequence_id: int) -> list[CardReadyEvent]:
        async with self._lock:
            return [ev for ev in self._history if ev.sequence_id > last_sequence_id]

    async def reset_for_tests(self) -> None:
        async with self._lock:
            self._connections.clear()
            self._sse_subscribers.clear()
            self._devices.clear()
            self._history.clear()
            self._sequence_id = 0


ws_manager = WebSocketStreamManager()
