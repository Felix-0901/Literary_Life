import logging
import secrets
from functools import lru_cache
from typing import Self
from zoneinfo import ZoneInfo

from pydantic import Field, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

logger = logging.getLogger(__name__)

# 曾經出現在範例檔或預設值的字串；任何人都看得到，不能拿來簽 token。
PLACEHOLDER_SECRETS = frozenset({"", "replace-me", "replace-with-a-long-random-secret"})
RECOMMENDED_SECRET_LENGTH = 32


class Settings(BaseSettings):
    """所有設定都來自環境變數。

    `env_ignore_empty` 讓 docker compose 的 `${VAR}` 在未設定時（會變成空字串）
    回到預設值，而不是把空字串當成設定。
    """

    model_config = SettingsConfigDict(
        env_file=".env", case_sensitive=True, env_ignore_empty=True, extra="ignore"
    )

    ENVIRONMENT: str = "development"
    APP_TIMEZONE: str = "Asia/Taipei"
    LOG_LEVEL: str = "INFO"

    DATABASE_URL: str = "postgresql+psycopg://literary_life:literary_life_dev@db:5432/literary_life"
    DB_POOL_SIZE: int = Field(default=5, ge=1)
    DB_MAX_OVERFLOW: int = Field(default=10, ge=0)

    BACKEND_CORS_ORIGINS: str = "http://localhost:3000,http://127.0.0.1:3000"

    SECRET_KEY: str = ""
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = Field(default=1440, ge=1)
    SESSION_ACCESS_TOKEN_EXPIRE_MINUTES: int = Field(default=30, ge=1)
    REFRESH_TOKEN_EXPIRE_DAYS: int = Field(default=60, ge=1)

    RATE_LIMIT_ENABLED: bool = True

    AI_API_URL: str = "https://api.openai.com/v1"
    AI_API_KEY: str = ""
    AI_MODEL: str = "gpt-4o-mini"
    AI_TIMEOUT_SECONDS: float = Field(default=60.0, gt=0)
    AI_REQUESTS_PER_HOUR: int = Field(default=60, ge=1)

    WHISPER_MODEL_SIZE: str = "small"
    WHISPER_MODEL_DIR: str = "/app/models"
    WHISPER_COMPUTE_TYPE: str = "int8"
    WHISPER_MAX_PENDING: int = Field(default=4, ge=1)
    MAX_AUDIO_UPLOAD_MB: int = Field(default=15, ge=1)
    MAX_AUDIO_SECONDS: int = Field(default=300, ge=10)

    @property
    def is_production(self) -> bool:
        return self.ENVIRONMENT.lower() == "production"

    @property
    def cors_origins(self) -> list[str]:
        return [origin.strip() for origin in self.BACKEND_CORS_ORIGINS.split(",") if origin.strip()]

    @property
    def timezone(self) -> ZoneInfo:
        return ZoneInfo(self.APP_TIMEZONE)

    @property
    def max_audio_upload_bytes(self) -> int:
        return self.MAX_AUDIO_UPLOAD_MB * 1024 * 1024

    @model_validator(mode="after")
    def _check_secret_key(self) -> Self:
        if self.SECRET_KEY in PLACEHOLDER_SECRETS:
            # 絕不用空字串或公開的範例值簽 token，否則任何人都能偽造登入。
            # 也不擋啟動：既有部署可能從未設定過，直接停止服務會比重新登入更糟。
            logger.log(
                logging.ERROR if self.is_production else logging.WARNING,
                "SECRET_KEY 未設定或仍是範例值，已改用臨時金鑰；每次重新啟動使用者都必須重新登入。"
                '請設定固定的值：python -c "import secrets; print(secrets.token_urlsafe(48))"',
            )
            self.SECRET_KEY = secrets.token_urlsafe(48)
        elif len(self.SECRET_KEY) < RECOMMENDED_SECRET_LENGTH:
            logger.warning("SECRET_KEY 少於 %d 個字元，建議更換", RECOMMENDED_SECRET_LENGTH)
        return self


@lru_cache
def get_settings() -> Settings:
    return Settings()
