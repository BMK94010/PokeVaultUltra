from __future__ import annotations

from functools import lru_cache
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_name: str = "KARDS Devin-iPhone-Bridge"
    app_version: str = "1.0.0"

    bridge_api_key: str = "pk_live_dev_local_testing_key_only"
    bridge_hmac_secret: str = ""
    bridge_require_hmac: bool = False
    bridge_hmac_tolerance_seconds: int = 60
    bridge_rate_limit_per_min: int = 60

    redis_url: str = "redis://localhost:6379/0"
    cache_ttl_seconds: int = 7 * 24 * 3600

    # External search APIs (all optional; local fallback always works)
    serper_api_key: str = ""
    pokemon_tcg_api_key: str = ""
    devin_api_key: str = ""

    # APNs (.p8 JWT)
    apns_key_path: str = ""
    apns_key_id: str = ""
    apns_team_id: str = ""
    apns_bundle_id: str = "com.pokevault.ultra"
    apns_use_sandbox: bool = False


@lru_cache
def get_settings() -> Settings:
    return Settings()
