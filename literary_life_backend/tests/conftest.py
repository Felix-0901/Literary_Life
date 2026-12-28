"""測試直接使用 PostgreSQL，並以 Alembic 遷移建立 schema。

唯一性限制、部分索引與 ON DELETE 都是由資料庫保證的行為，
用 SQLite 或 create_all 測試等於沒測到正式環境會執行的東西。
"""

import os
from collections.abc import Callable, Iterator
from dataclasses import dataclass
from typing import Any

import pytest
from sqlalchemy import make_url, text

DEFAULT_DATABASE_URL = (
    "postgresql+psycopg://literary_life:literary_life@localhost:5432/literary_life_test"
)
DATABASE_URL = os.environ.get("TEST_DATABASE_URL", DEFAULT_DATABASE_URL)
if not (make_url(DATABASE_URL).database or "").endswith("_test"):
    raise pytest.UsageError("測試會清空資料庫，TEST_DATABASE_URL 的資料庫名稱必須以 _test 結尾")

os.environ.update(
    ENVIRONMENT="development",
    DATABASE_URL=DATABASE_URL,
    SECRET_KEY="test-secret-key-that-is-long-enough-for-hs256",
    BACKEND_CORS_ORIGINS="https://app.example.com",
    AI_API_KEY="test-ai-key",
    AI_API_URL="https://ai.example.com/v1",
    APP_TIMEZONE="Asia/Taipei",
)

from alembic.config import Config  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy import Engine, create_engine  # noqa: E402
from sqlalchemy.orm import Session  # noqa: E402

from alembic import command  # noqa: E402
from app.core.database import Base, SessionLocal, engine  # noqa: E402
from app.core.rate_limit import limiter  # noqa: E402
from app.main import create_app  # noqa: E402


def alembic_config(url: str = DATABASE_URL) -> Config:
    config = Config("alembic.ini")
    config.attributes.update(database_url=url, skip_logging=True)
    return config


def recreate_database(url: str) -> None:
    target = make_url(url)
    admin = create_engine(target.set(database="postgres"), isolation_level="AUTOCOMMIT")
    with admin.connect() as connection:
        connection.execute(text(f'DROP DATABASE IF EXISTS "{target.database}" WITH (FORCE)'))
        connection.execute(text(f'CREATE DATABASE "{target.database}"'))
    admin.dispose()


@pytest.fixture(scope="session", autouse=True)
def _schema() -> Iterator[None]:
    recreate_database(DATABASE_URL)
    command.upgrade(alembic_config(), "head")
    yield
    engine.dispose()


@pytest.fixture(autouse=True)
def _clean_state() -> Iterator[None]:
    limiter.reset()
    yield
    tables = ", ".join(table.name for table in Base.metadata.sorted_tables)
    with engine.begin() as connection:
        connection.execute(text(f"TRUNCATE {tables} RESTART IDENTITY CASCADE"))


@pytest.fixture
def app() -> Any:
    return create_app()


@pytest.fixture
def client(app: Any) -> Iterator[TestClient]:
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture
def db(client: TestClient) -> Iterator[Session]:
    """依賴 client：App 關閉時會釋放連線池，這個 session 必須先結束。"""
    with SessionLocal() as session:
        yield session


@dataclass
class Account:
    """以某個使用者的身分呼叫 API。"""

    client: TestClient
    id: int
    nickname: str
    email: str
    user_code: str
    tokens: dict[str, Any]

    @property
    def headers(self) -> dict[str, str]:
        return {"Authorization": f"Bearer {self.tokens['access_token']}"}

    def request(self, method: str, path: str, *, expect: int = 200, **kwargs: Any) -> Any:
        response = self.client.request(method, path, headers=self.headers, **kwargs)
        assert response.status_code == expect, f"{response.status_code}: {response.text}"
        return response.json() if response.content else None

    def get(self, path: str, **kwargs: Any) -> Any:
        return self.request("GET", path, **kwargs)

    def post(self, path: str, json: Any = None, *, expect: int = 201, **kwargs: Any) -> Any:
        return self.request("POST", path, json=json, expect=expect, **kwargs)

    def put(self, path: str, json: Any = None, **kwargs: Any) -> Any:
        return self.request("PUT", path, json=json, **kwargs)

    def delete(self, path: str, *, expect: int = 204, **kwargs: Any) -> Any:
        return self.request("DELETE", path, expect=expect, **kwargs)

    def write(self, title: str = "雨停之前", *, publish: bool = False, **fields: Any) -> int:
        work = self.post("/api/works/", {"title": title, "content": "雨下得很慢。", **fields})
        if publish:
            self.post(f"/api/works/{work['id']}/publish", expect=200)
        return int(work["id"])

    def befriend(self, other: "Account") -> int:
        friendship = self.post("/api/friends/request", {"addressee_id": other.id})
        other.put(f"/api/friends/{friendship['id']}/accept")
        return int(friendship["id"])


SignUp = Callable[..., Account]


@pytest.fixture
def sign_up(client: TestClient) -> SignUp:
    def _sign_up(nickname: str = "小滿", **overrides: Any) -> Account:
        number = _sign_up.counter = getattr(_sign_up, "counter", 0) + 1  # type: ignore[attr-defined]
        payload = {
            "nickname": nickname,
            "email": f"user{number}@example.com",
            "password": "correct-horse",
            "confirm_password": "correct-horse",
            **overrides,
        }
        response = client.post("/api/auth/register", json=payload)
        assert response.status_code == 201, response.text
        tokens = response.json()
        user = tokens["user"]
        return Account(client, user["id"], nickname, user["email"], user["user_code"], tokens)

    return _sign_up


@pytest.fixture
def scratch_url() -> Iterator[str]:
    """遷移測試專用的空資料庫，不影響其他測試共用的 schema。"""
    target = make_url(DATABASE_URL)
    url = target.set(database=f"{target.database}_migration")
    rendered = url.render_as_string(hide_password=False)
    recreate_database(rendered)
    yield rendered
    admin = create_engine(target.set(database="postgres"), isolation_level="AUTOCOMMIT")
    with admin.connect() as connection:
        connection.execute(text(f'DROP DATABASE "{url.database}" WITH (FORCE)'))
    admin.dispose()


@pytest.fixture
def scratch(scratch_url: str) -> Iterator[Engine]:
    engine = create_engine(scratch_url)
    yield engine
    engine.dispose()
