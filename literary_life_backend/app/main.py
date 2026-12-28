from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

import httpx2 as httpx
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import inspect

from app import __version__
from app.api.routes import (
    ai,
    auth,
    cycles,
    friends,
    groups,
    inspirations,
    notifications,
    quotes,
    responses,
    shares,
    system,
    works,
)
from app.core.config import Settings, get_settings
from app.core.database import SessionLocal, engine
from app.core.errors import install_error_handlers
from app.core.logging import configure_logging
from app.core.middleware import (
    MaintenanceGate,
    MaintenanceMiddleware,
    RequestContextMiddleware,
)
from app.models import Quote
from app.services.ai.assistant import WritingAssistant
from app.services.ai.client import OpenAICompatibleClient
from app.services.quotes import seed_quotes
from app.services.speech import Transcriber
from app.services.system import active_maintenance

LOCALHOST_ORIGINS = r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$"


def _maintenance_message() -> str | None:
    with SessionLocal() as db:
        maintenance = active_maintenance(db)
        return None if maintenance is None else maintenance.message


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncIterator[None]:
    settings: Settings = app.state.settings
    if inspect(engine).has_table(Quote.__tablename__):
        with SessionLocal() as db:
            seed_quotes(db)

    app.state.transcriber = Transcriber(settings)
    async with httpx.AsyncClient(timeout=settings.AI_TIMEOUT_SECONDS) as http:
        app.state.assistant = WritingAssistant(
            OpenAICompatibleClient(
                http,
                base_url=settings.AI_API_URL,
                api_key=settings.AI_API_KEY,
                model=settings.AI_MODEL,
            )
        )
        yield
    app.state.transcriber.close()
    engine.dispose()


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or get_settings()
    configure_logging(settings.LOG_LEVEL)

    app = FastAPI(
        title="拾字日常 Literary Life API",
        description="記錄靈感、寫作與分享的後端服務。",
        version=__version__,
        lifespan=lifespan,
        docs_url=None if settings.is_production else "/docs",
        redoc_url=None if settings.is_production else "/redoc",
        openapi_url=None if settings.is_production else "/openapi.json",
    )
    app.state.settings = settings
    install_error_handlers(app)

    # add_middleware 越晚加的越外層。CORS 必須在最外層：維護中（503）與未預期錯誤（500）
    # 的回應也要帶 CORS 標頭，網頁版才讀得到內容。
    app.add_middleware(MaintenanceMiddleware, gate=MaintenanceGate(_maintenance_message))
    app.add_middleware(RequestContextMiddleware)
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_origin_regex=None if settings.is_production else LOCALHOST_ORIGINS,
        allow_credentials=True,
        allow_methods=["GET", "POST", "PUT", "DELETE"],
        allow_headers=["Authorization", "Content-Type", "X-Request-ID"],
        expose_headers=["Retry-After", "X-Request-ID"],
    )

    for module in (
        system,
        auth,
        quotes,
        inspirations,
        cycles,
        works,
        shares,
        responses,
        friends,
        groups,
        notifications,
        ai,
    ):
        app.include_router(module.router)
    return app


app = create_app()
