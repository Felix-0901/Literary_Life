import logging
import re
import time
import uuid
from collections.abc import Callable

import anyio.to_thread
from fastapi.responses import JSONResponse
from sqlalchemy.exc import SQLAlchemyError
from starlette.datastructures import Headers, MutableHeaders
from starlette.types import ASGIApp, Message, Receive, Scope, Send

from app.core.errors import internal_error_response
from app.core.logging import request_id_var

access_logger = logging.getLogger("literary_life.access")
logger = logging.getLogger(__name__)

_SAFE_REQUEST_ID = re.compile(r"[A-Za-z0-9._-]{8,64}")


class RequestContextMiddleware:
    """指派 request id、寫存取紀錄，並把未處理的例外轉成 JSON。

    例外在這裡處理（而不是交給 Starlette 最外層的 ServerErrorMiddleware），
    回應才會經過 CORS 層；否則瀏覽器只會看到一個無法解讀的跨來源錯誤。
    """

    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        incoming = Headers(scope=scope).get("x-request-id", "")
        request_id = incoming if _SAFE_REQUEST_ID.fullmatch(incoming) else uuid.uuid4().hex
        token = request_id_var.set(request_id)
        started = time.perf_counter()
        status_code: int | None = None

        async def send_with_request_id(message: Message) -> None:
            nonlocal status_code
            if message["type"] == "http.response.start":
                status_code = message["status"]
                MutableHeaders(scope=message)["X-Request-ID"] = request_id
            await send(message)

        try:
            await self.app(scope, receive, send_with_request_id)
        except Exception:
            logger.exception("未處理的例外")
            if status_code is not None:
                raise
            await internal_error_response()(scope, receive, send_with_request_id)
        finally:
            access_logger.info(
                "%s %s",
                scope["method"],
                scope["path"],
                extra={
                    "event": "http_request",
                    "method": scope["method"],
                    "path": scope["path"],
                    "status_code": status_code,
                    "duration_ms": round((time.perf_counter() - started) * 1000, 2),
                },
            )
            request_id_var.reset(token)


class MaintenanceGate:
    """查詢目前是否維護中，結果快取數秒，避免每個請求都多打一次資料庫。"""

    def __init__(
        self,
        load_message: Callable[[], str | None],
        ttl_seconds: float = 2.0,
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        self._load_message = load_message
        self._ttl = ttl_seconds
        self._clock = clock
        self._expires_at = 0.0
        self._message: str | None = None

    async def current_message(self) -> str | None:
        if self._clock() >= self._expires_at:
            try:
                self._message = await anyio.to_thread.run_sync(self._load_message)
            except SQLAlchemyError:
                # 查不到維護狀態不代表正在維護；放行並讓實際的端點回報資料庫錯誤。
                logger.exception("無法讀取維護狀態")
                self._message = None
            self._expires_at = self._clock() + self._ttl
        return self._message


class MaintenanceMiddleware:
    ALLOWED_PATHS = frozenset(
        {"/", "/healthz", "/readyz", "/api/maintenance/active", "/openapi.json", "/docs", "/redoc"}
    )

    def __init__(self, app: ASGIApp, gate: MaintenanceGate) -> None:
        self.app = app
        self.gate = gate

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] == "http" and scope["path"] not in self.ALLOWED_PATHS:
            message = await self.gate.current_message()
            if message is not None:
                response = JSONResponse(
                    status_code=503,
                    content={"detail": "服務維護中", "message": message, "code": "maintenance"},
                )
                await response(scope, receive, send)
                return
        await self.app(scope, receive, send)
