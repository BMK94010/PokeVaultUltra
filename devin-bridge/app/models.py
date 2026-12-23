from __future__ import annotations

from datetime import datetime, timezone
from enum import Enum
from typing import Any, Optional
import uuid

from pydantic import BaseModel, Field


class SessionCategory(str, Enum):
    cards_fr = "cards_fr"
    cards_jp = "cards_jp"
    sealed_fr = "sealed_fr"
    sealed_jp = "sealed_jp"
    cards_kr = "cards_kr"
    sealed_kr = "sealed_kr"
    grading = "grading"


class MarketPrices(BaseModel):
    cardmarket_trend_eur: float = 0.0
    cardmarket_low_eur: Optional[float] = None
    tcgplayer_market_usd: Optional[float] = None
    currency: str = "EUR"
    updated_at: datetime = Field(default_factory=lambda: datetime.now(timezone.utc))


class CardLinks(BaseModel):
    google_source: Optional[str] = None
    cardmarket: Optional[str] = None


class PushCardBody(BaseModel):
    id: str
    name: str
    set_name: str
    number: str = ""
    rarity: str = "Unknown"
    language: str = "FR"
    condition_estimate: Optional[str] = "NM"
    grading_estimate: Optional[str] = None
    image_url: Optional[str] = None
    price_trend_7d: Optional[str] = None
    market_prices: MarketPrices = Field(default_factory=MarketPrices)
    links: CardLinks = Field(default_factory=CardLinks)


class DeliveryOptions(BaseModel):
    priority: str = "high"
    trigger_haptic: bool = True
    show_notification: bool = True
    update_live_activity: bool = True


class PushCardRequest(BaseModel):
    job_id: str = Field(default_factory=lambda: f"krd_{uuid.uuid4().hex[:12]}")
    request_id: str = Field(default_factory=lambda: f"req_{uuid.uuid4().hex[:12]}")
    source: str = "devin_turbo_search"
    session_category: SessionCategory = SessionCategory.cards_fr
    latency_ms: int = 0
    confidence: float = Field(default=0.95, ge=0.0, le=1.0)
    auto_add_eligible: bool = True
    card: PushCardBody
    delivery: DeliveryOptions = Field(default_factory=DeliveryOptions)


class MiniDeckCard(BaseModel):
    external_id: str
    name: str
    set_name: str
    number: str
    rarity: str
    language: str
    condition_estimate: Optional[str] = None
    grading_estimate: Optional[str] = None
    price_eur: float
    price_trend_7d: Optional[str] = None
    image_url: Optional[str] = None


class CardReadyPayload(BaseModel):
    job_id: str
    session_type: SessionCategory
    confidence: float
    auto_add_eligible: bool
    card: MiniDeckCard


class CardReadyEvent(BaseModel):
    event: str = "CARD_READY"
    sequence_id: int
    timestamp: datetime = Field(default_factory=lambda: datetime.now(timezone.utc))
    payload: CardReadyPayload


class DeviceRegisterRequest(BaseModel):
    device_id: str = Field(..., min_length=3, max_length=128)
    apns_token: str = Field(..., min_length=8, max_length=256)
    environment: str = Field(default="production", pattern="^(production|sandbox)$")
    app_version: str = "17.0.0"


class TurboSearchRequest(BaseModel):
    job_id: str = Field(default_factory=lambda: f"krd_{uuid.uuid4().hex[:12]}")
    request_id: str = Field(default_factory=lambda: f"req_{uuid.uuid4().hex[:12]}")
    ocr_name: str = ""
    ocr_number: str = ""
    ocr_raw: str = ""
    phash: str = ""
    language_hint: str = "FR"
    is_sealed: bool = False
    image_base64: Optional[str] = None
    push_to_device: bool = True


class RequeueRequest(BaseModel):
    job_id: str
    session_category: SessionCategory = SessionCategory.cards_fr
    reason: str = "user_swipe_requeue"


class ErrorDetail(BaseModel):
    code: str
    message: str
    retry_after_seconds: Optional[int] = None
    request_id: str = Field(default_factory=lambda: f"req_{uuid.uuid4().hex[:10]}")


class ErrorEnvelope(BaseModel):
    error: ErrorDetail


def build_card_ready_event(req: PushCardRequest, sequence_id: int) -> CardReadyEvent:
    return CardReadyEvent(
        sequence_id=sequence_id,
        payload=CardReadyPayload(
            job_id=req.job_id,
            session_type=req.session_category,
            confidence=req.confidence,
            auto_add_eligible=req.auto_add_eligible and req.confidence >= 0.95,
            card=MiniDeckCard(
                external_id=req.card.id,
                name=req.card.name,
                set_name=req.card.set_name,
                number=req.card.number,
                rarity=req.card.rarity,
                language=req.card.language,
                condition_estimate=req.card.condition_estimate,
                grading_estimate=req.card.grading_estimate,
                price_eur=req.card.market_prices.cardmarket_trend_eur,
                price_trend_7d=req.card.price_trend_7d,
                image_url=req.card.image_url,
            ),
        ),
    )


def error_response(
    code: str,
    message: str,
    retry_after_seconds: Optional[int] = None,
    request_id: Optional[str] = None,
) -> dict[str, Any]:
    return ErrorEnvelope(
        error=ErrorDetail(
            code=code,
            message=message,
            retry_after_seconds=retry_after_seconds,
            request_id=request_id or f"req_{uuid.uuid4().hex[:10]}",
        )
    ).model_dump()
