from __future__ import annotations

from fastapi import APIRouter, Depends, Request

from app.config import Settings, get_settings
from app.models import RequeueRequest, TurboSearchRequest
from app.routes.push_routes import deliver_push_card
from app.search.cache_service import L2CardCacheService
from app.search.orchestrator import TurboSearchOrchestrator
from app.search.session_router import session_router
from app.security.rate_limit import enforce_rate_limit

router = APIRouter(prefix="/v1", tags=["search"])

_shared_cache = L2CardCacheService()


def get_l2_cache(request: Request, settings: Settings = Depends(get_settings)) -> L2CardCacheService:
    redis_client = getattr(request.app.state, "redis", None)
    _shared_cache.redis = redis_client
    _shared_cache.ttl_seconds = settings.cache_ttl_seconds
    return _shared_cache


@router.post("/search/turbo")
async def search_turbo(
    req: TurboSearchRequest,
    _api_key: str = Depends(enforce_rate_limit),
    settings: Settings = Depends(get_settings),
    cache: L2CardCacheService = Depends(get_l2_cache),
) -> dict:
    orchestrator = TurboSearchOrchestrator(settings=settings, cache=cache)
    result = await orchestrator.execute(req)
    push_req = result["push_request"]

    delivery = None
    if req.push_to_device:
        delivery = await deliver_push_card(push_req, settings)

    return {
        "job_id": req.job_id,
        "request_id": req.request_id,
        "cache_status": result["cache_status"],
        "winning_branch": result["winning_branch"],
        "latency_ms": result["latency_ms"],
        "route": result["route"],
        "card": push_req.card.model_dump(mode="json"),
        "confidence": push_req.confidence,
        "delivery": delivery,
    }


@router.post("/queue")
async def enqueue_scan(
    req: TurboSearchRequest,
    _api_key: str = Depends(enforce_rate_limit),
    settings: Settings = Depends(get_settings),
    cache: L2CardCacheService = Depends(get_l2_cache),
) -> dict:
    return await search_turbo(req=req, _api_key=_api_key, settings=settings, cache=cache)


@router.post("/queue/requeue")
async def requeue_job(
    req: RequeueRequest,
    _api_key: str = Depends(enforce_rate_limit),
) -> dict:
    route_info = session_router.route(req.session_category)
    return {
        "status": "requeued",
        "job_id": req.job_id,
        "reason": req.reason,
        "route": route_info,
    }
