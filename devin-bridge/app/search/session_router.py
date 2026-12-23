from __future__ import annotations

from dataclasses import dataclass
from typing import Dict

from app.models import SessionCategory
from app.search.normalizer import has_japanese


@dataclass
class SessionSlot:
    category: SessionCategory
    session_id: str
    requests_handled: int = 0
    limit_threshold: int = 40


class DevinSessionRouter:
    """Routes scans to specialized KARDS Devin sessions (FR + JP only) and flags auto-respawn."""

    DEFAULT_SESSIONS: Dict[SessionCategory, str] = {
        SessionCategory.cards_fr: "25610b21d9ea4d419ac7de813e0edb41",
        SessionCategory.cards_jp: "ddfa300507e248e5888c4223a27acad2",
        SessionCategory.sealed_fr: "b5a6256d9bab4893a7d3deb4f3aaeeb0",
        SessionCategory.sealed_jp: "0af66efc220846fa94aad12d444bc543",
        SessionCategory.grading: "25610b21d9ea4d419ac7de813e0edb41",
    }

    def __init__(self) -> None:
        self._slots: Dict[SessionCategory, SessionSlot] = {
            cat: SessionSlot(category=cat, session_id=sid)
            for cat, sid in self.DEFAULT_SESSIONS.items()
        }

    def infer_category(self, ocr_text: str, language_hint: str, is_sealed: bool) -> SessionCategory:
        hint = (language_hint or "").upper()
        if hint == "JP" or has_japanese(ocr_text):
            return SessionCategory.sealed_jp if is_sealed else SessionCategory.cards_jp
        return SessionCategory.sealed_fr if is_sealed else SessionCategory.cards_fr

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
