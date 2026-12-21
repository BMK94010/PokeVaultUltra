from __future__ import annotations

from contextlib import asynccontextmanager
import logging

from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import JSONResponse

from app.config import get_settings
from app.routes import device_routes, push_routes, search_routes
from app.security.rate_limit import configure_rate_limiter

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(name)s %(message)s",
)
logger = logging.getLogger("kards.bridge")


@asynccontextmanager
async def lifespan(app: FastAPI):
    settings = get_settings()
    redis_client = None
    try:
        import redis.asyncio as aioredis

        candidate = aioredis.from_url(settings.redis_url, decode_responses=True, socket_connect_timeout=1)
        await candidate.ping()
        redis_client = candidate
        logger.info("Connected to Redis L2 at %s", settings.redis_url)
    except Exception:
        logger.info("Redis unavailable; using in-memory L2 & rate-limit fallback.")

    app.state.redis = redis_client
    configure_rate_limiter(redis_client, settings.bridge_rate_limit_per_min)
    yield
    if redis_client is not None:
        await redis_client.aclose()


def create_app() -> FastAPI:
    settings = get_settings()
    app = FastAPI(
        title=settings.app_name,
        version=settings.app_version,
        lifespan=lifespan,
    )

    @app.exception_handler(HTTPException)
    async def standardized_http_exception(_request: Request, exc: HTTPException):
        if isinstance(exc.detail, dict) and "error" in exc.detail:
            return JSONResponse(status_code=exc.status_code, content=exc.detail, headers=exc.headers)
        return JSONResponse(
            status_code=exc.status_code,
            content={"error": {"code": f"HTTP_{exc.status_code}", "message": str(exc.detail)}},
            headers=exc.headers,
        )

    @app.get("/health")
    async def health() -> dict:
        return {"status": "ok", "service": settings.app_name, "version": settings.app_version}

    app.include_router(device_routes.router)
    app.include_router(push_routes.router)
    app.include_router(search_routes.router)
    return app


app = create_app()
