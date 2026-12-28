import logging
from functools import lru_cache
from pathlib import Path

from alembic.config import Config
from alembic.script import ScriptDirectory
from fastapi import APIRouter
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from app import __version__
from app.api.deps import Db
from app.core.config import get_settings
from app.core.errors import NotFound
from app.models import Announcement
from app.schemas.system import AnnouncementResponse, MaintenanceStatusResponse
from app.services import system as service

logger = logging.getLogger(__name__)

router = APIRouter(tags=["系統"])


@router.get("/")
def root() -> dict[str, str]:
    return {
        "name": "拾字日常 Literary Life",
        "version": __version__,
        "description": "把生活拾起，寫成文字。",
    }


@router.get("/healthz")
def healthz() -> dict[str, str]:
    """存活檢查：行程還能回應就是健康，不查資料庫，避免資料庫短暫異常時容器被反覆重啟。"""
    return {
        "status": "ok",
        "environment": get_settings().ENVIRONMENT,
        "version": __version__,
    }


@lru_cache
def expected_revision() -> str | None:
    root_dir = Path(__file__).resolve().parents[3]
    config = Config(root_dir / "alembic.ini")
    config.set_main_option("script_location", str(root_dir / "alembic"))
    return ScriptDirectory.from_config(config).get_current_head()


@router.get("/readyz")
def readyz(db: Db) -> JSONResponse:
    """就緒檢查：資料庫連得上，而且 schema 是這個版本需要的。"""
    checks = {"database": "ok", "migrations": "ok"}
    try:
        current = db.scalar(text("SELECT version_num FROM alembic_version"))
        if current != expected_revision():
            checks["migrations"] = "outdated"
    except SQLAlchemyError:
        logger.exception("就緒檢查無法讀取資料庫")
        checks = {"database": "unavailable", "migrations": "unknown"}
    ready = set(checks.values()) == {"ok"}
    return JSONResponse(
        status_code=200 if ready else 503,
        content={"status": "ready" if ready else "not_ready", "checks": checks},
    )


@router.get("/api/announcements/active", response_model=AnnouncementResponse)
def get_active_announcement(db: Db) -> Announcement:
    announcement = service.active_announcement(db)
    if announcement is None:
        raise NotFound("目前沒有公告")
    return announcement


@router.get("/api/maintenance/active")
def get_maintenance_status(db: Db) -> MaintenanceStatusResponse:
    maintenance = service.active_maintenance(db)
    if maintenance is None:
        return MaintenanceStatusResponse(is_active=False)
    return MaintenanceStatusResponse.model_validate(maintenance)
