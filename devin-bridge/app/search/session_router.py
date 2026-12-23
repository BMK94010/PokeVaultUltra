from __future__ import annotations

from dataclasses import dataclass
from typing import Dict

from app.models import SessionCategory
from app.search.normalizer import has_kana


@dataclass
class SessionSlot:
    category: SessionCategory
    session_id: str
    requests_handled: int = 0
    limit_threshold: int = 40


class DevinSessionRouter:
    """Routes scans to specialized KARDS Devin sessions (FR + JP priority, KR compatible) and flags auto-respawn."""

    DEFAULT_SESSIONS: Dict[SessionCategory, str] = {
        SessionCategory.cards_fr: "ddb0e7cacbfd4582bcbc975be52809d4",
        SessionCategory.cards_jp: "95227d340c6241b3a0139672230a93ac",
        SessionCategory.sealed_fr: "37f4a10cf9324c96b8e3fa9261401215",
        SessionCategory.sealed_jp: "a38780b0e52b4f61ad0df85c93f2bf78",
        SessionCategory.grading: "ddb0e7cacbfd4582bcbc975be52809d4",
    }

    def __init__(self) -> None:
        self._slots: Dict[SessionCategory, SessionSlot] = {
            cat: SessionSlot(category=cat, session_id=sid)
            for cat, sid in self.DEFAULT_SESSIONS.items()
        }

    def infer_category(self, ocr_text: str, language_hint: str, is_sealed: bool) -> SessionCategory:
        is_jp = language_hint.upper() in ("JP", "JA") or has_kana(ocr_text)
        if is_sealed:
            return SessionCategory.sealed_jp if is_jp else SessionCategory.sealed_fr
        return SessionCategory.cards_jp if is_jp else SessionCategory.cards_fr

    def route(self, category: SessionCategory) -> dict:
        slot = self._slots[category]
        slot.requests_handled += 1
        needs_respawn = slot.requests_handled >= slot.limit_threshold
        return {
            "category": category.value,
            "session_id": slot.session_id,
            "requests_handled": slot.requests_handled,
            "needs_respawn": needs_respawn,
        }


session_router = DevinSessionRouter()
