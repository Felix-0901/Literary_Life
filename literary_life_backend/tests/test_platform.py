"""設定、健康檢查、維護模式、CORS 與限流。"""

import json
import logging

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError

from app.core.config import Settings
from app.core.database import get_db
from app.core.logging import JsonFormatter
from app.core.middleware import MaintenanceGate
from app.core.rate_limit import SlidingWindowLimiter
from app.main import create_app
from app.models import Announcement, MaintenanceConfig

ORIGIN = {"Origin": "https://app.example.com"}


# ── 設定 ──────────────────────────────────────────────────────────────────────


@pytest.mark.parametrize("environment", ["production", "development"])
@pytest.mark.parametrize("secret", ["", "replace-me", "replace-with-a-long-random-secret"])
def test_tokens_are_never_signed_with_a_missing_or_public_secret(environment, secret):
    """既有部署可能沒有設定 SECRET_KEY：服務要能啟動，但不能用大家都知道的金鑰。"""
    first = Settings(ENVIRONMENT=environment, SECRET_KEY=secret)
    second = Settings(ENVIRONMENT=environment, SECRET_KEY=secret)
    assert len(first.SECRET_KEY) > 32
    assert first.SECRET_KEY != second.SECRET_KEY


def test_a_configured_secret_is_used_as_is():
    assert Settings(ENVIRONMENT="production", SECRET_KEY="short").SECRET_KEY == "short"


def test_blank_environment_variables_fall_back_to_defaults(monkeypatch):
    """docker compose 會把未設定的 ${VAR} 傳成空字串。"""
    monkeypatch.setenv("AI_API_URL", "")
    monkeypatch.setenv("AI_TIMEOUT_SECONDS", "")
    settings = Settings()
    assert settings.AI_API_URL == "https://api.openai.com/v1"
    assert settings.AI_TIMEOUT_SECONDS == 60


def test_production_hides_the_interactive_docs():
    app = create_app(Settings(ENVIRONMENT="production", SECRET_KEY="x" * 40))
    client = TestClient(app)
    for path in ("/docs", "/redoc", "/openapi.json"):
        assert client.get(path).status_code == 404


# ── 健康檢查與錯誤 ────────────────────────────────────────────────────────────


def test_liveness_and_readiness(client):
    assert client.get("/healthz").json()["status"] == "ok"
    assert client.get("/readyz").json() == {
        "status": "ready",
        "checks": {"database": "ok", "migrations": "ok"},
    }


def test_readiness_fails_while_liveness_survives_a_database_outage(app, client):
    class BrokenSession:
        def scalar(self, *_):
            raise OperationalError("select", {}, Exception("down"))

    app.dependency_overrides[get_db] = BrokenSession
    assert client.get("/healthz").status_code == 200
    response = client.get("/readyz")
    assert response.status_code == 503
    assert response.json()["checks"]["database"] == "unavailable"


def test_unexpected_errors_are_json_with_cors_and_a_request_id(app):
    @app.get("/boom")
    def boom() -> None:
        raise RuntimeError("password=hunter2")

    with TestClient(app) as client:
        response = client.get("/boom", headers={**ORIGIN, "X-Request-ID": "trace-1234"})
    assert response.status_code == 500
    assert response.json() == {
        "detail": "伺服器發生錯誤，請稍後再試",
        "code": "internal_error",
        "request_id": "trace-1234",
    }
    assert response.headers["X-Request-ID"] == "trace-1234"
    assert response.headers["Access-Control-Allow-Origin"] == ORIGIN["Origin"]


def test_request_ids_from_outside_are_sanitised(client):
    response = client.get("/healthz", headers={"X-Request-ID": 'x" injected'})
    assert len(response.headers["X-Request-ID"]) == 32


def test_log_lines_are_json():
    record = logging.makeLogRecord(
        {"name": "app", "levelname": "INFO", "msg": "寫入 %d 筆", "args": (3,), "status_code": 200}
    )
    line = json.loads(JsonFormatter().format(record))
    assert (line["message"], line["status_code"], line["level"]) == ("寫入 3 筆", 200, "INFO")


@pytest.mark.parametrize(
    ("origin", "allowed"),
    [
        ("https://app.example.com", True),
        ("http://localhost:5000", True),
        ("https://evil.example.org", False),
    ],
)
def test_cors_origins(client, origin, allowed):
    response = client.get("/healthz", headers={"Origin": origin})
    assert ("Access-Control-Allow-Origin" in response.headers) is allowed


# ── 維護模式與公告 ────────────────────────────────────────────────────────────


def test_maintenance_mode_is_readable_by_the_web_app(db):
    db.add(MaintenanceConfig(is_active=True, message="今晚升級資料庫"))
    db.commit()
    with TestClient(create_app()) as client:
        response = client.get("/api/quotes/daily", headers=ORIGIN)
        assert response.status_code == 503
        assert response.json()["message"] == "今晚升級資料庫"
        # 缺少這個標頭時，瀏覽器會擋下回應，網頁版只會顯示「連線失敗」。
        assert response.headers["Access-Control-Allow-Origin"] == ORIGIN["Origin"]
        assert client.get("/healthz").status_code == 200
        assert client.get("/api/maintenance/active").json()["is_active"] is True


@pytest.mark.anyio
@pytest.mark.parametrize("anyio_backend", ["asyncio"])
async def test_maintenance_status_is_cached_briefly():
    now = 0.0
    messages = iter([None, "維護中"])
    gate = MaintenanceGate(lambda: next(messages), ttl_seconds=2, clock=lambda: now)
    assert await gate.current_message() is None
    now = 1.9
    assert await gate.current_message() is None
    now = 2.1
    assert await gate.current_message() == "維護中"


def test_active_announcement(client, db):
    assert client.get("/api/announcements/active").status_code == 404
    db.add_all(
        [
            Announcement(title="舊", content="…", is_active=False),
            Announcement(title="新功能", content="夜讀模式上線"),
        ]
    )
    db.commit()
    assert client.get("/api/announcements/active").json()["title"] == "新功能"


# ── 限流 ──────────────────────────────────────────────────────────────────────


def test_sliding_window():
    now = 0.0
    limiter = SlidingWindowLimiter(clock=lambda: now)

    def hit(key="a"):
        return limiter.hit(key, limit=2, window=10)

    assert [hit(), hit()] == [None, None]
    assert hit() == 10
    assert hit("b") is None
    now = 10.5
    assert hit() is None


def test_limiter_memory_is_bounded():
    limiter = SlidingWindowLimiter(clock=lambda: 0.0, max_keys=100)
    for index in range(1000):
        limiter.hit(str(index), limit=1, window=10)
    assert len(limiter._hits) <= 101
