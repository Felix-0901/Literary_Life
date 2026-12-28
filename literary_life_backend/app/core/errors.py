"""統一的錯誤格式。

已上架的 2.x App 只會讀 `detail` 並直接顯示在畫面上，所以 `detail` 永遠是一句
使用者看得懂的中文；給程式判斷的資訊放在額外的 `code` 與 `errors`。
"""

import logging
from collections.abc import Sequence
from http import HTTPStatus
from typing import Any

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from app.core.logging import request_id_var

logger = logging.getLogger(__name__)


class AppError(Exception):
    status_code: int = HTTPStatus.BAD_REQUEST
    code: str = "bad_request"

    def __init__(self, detail: str, *, headers: dict[str, str] | None = None) -> None:
        super().__init__(detail)
        self.detail = detail
        self.headers = headers


class BadRequest(AppError):
    pass


class Unauthorized(AppError):
    status_code = HTTPStatus.UNAUTHORIZED
    code = "unauthorized"

    def __init__(self, detail: str = "登入已失效，請重新登入") -> None:
        super().__init__(detail, headers={"WWW-Authenticate": "Bearer"})


class Forbidden(AppError):
    status_code = HTTPStatus.FORBIDDEN
    code = "forbidden"


class NotFound(AppError):
    status_code = HTTPStatus.NOT_FOUND
    code = "not_found"


class PayloadTooLarge(AppError):
    status_code = HTTPStatus.REQUEST_ENTITY_TOO_LARGE
    code = "payload_too_large"


class UnsupportedMedia(AppError):
    status_code = HTTPStatus.UNSUPPORTED_MEDIA_TYPE
    code = "unsupported_media_type"


class TooManyRequests(AppError):
    status_code = HTTPStatus.TOO_MANY_REQUESTS
    code = "rate_limited"

    def __init__(self, detail: str, *, retry_after: int) -> None:
        super().__init__(detail, headers={"Retry-After": str(max(1, retry_after))})


class UpstreamError(AppError):
    """外部服務（AI、語音模型）失敗。

    固定回 502：App 看到 503 會切換成整頁的「維護中」畫面。
    """

    status_code = HTTPStatus.BAD_GATEWAY
    code = "upstream_error"


FIELD_LABELS = {
    "addressee_id": "好友",
    "bio": "個人簡介",
    "confirm_password": "確認密碼",
    "content": "內容",
    "context": "內文",
    "current_password": "目前的密碼",
    "cycle_type": "週期天數",
    "description": "介紹",
    "detail_text": "細節描寫",
    "email": "電子郵件",
    "event_time": "時間",
    "feeling": "感受",
    "genre": "文體",
    "hashtags": "標籤",
    "inspirations": "靈感",
    "invite_code": "群組代碼",
    "keywords": "關鍵字",
    "location": "地點",
    "message": "留言",
    "name": "名稱",
    "new_password": "新密碼",
    "nickname": "暱稱",
    "object_or_event": "事件或物品",
    "password": "密碼",
    "q": "搜尋文字",
    "title": "標題",
    "visibility": "可見範圍",
    "work_type": "作品類型",
}


def _describe(error: dict[str, Any]) -> str:
    field = next(
        (part for part in reversed(error["loc"]) if isinstance(part, str) and part != "body"), ""
    )
    label = FIELD_LABELS.get(field, field or "送出的資料")
    context = error.get("ctx", {})
    match error["type"]:
        case "missing":
            return f"缺少{label}"
        case "string_too_short" | "too_short":
            minimum = context["min_length"]
            return f"{label}不可空白" if minimum == 1 else f"{label}至少 {minimum} 個字元"
        case "string_too_long" | "too_long":
            unit = "筆" if isinstance(error.get("input"), list) else "個字元"
            return f"{label}不可超過 {context['max_length']} {unit}"
        case "value_error" if field == "email":
            return "電子郵件格式不正確"
        case _:
            return f"{label}格式不正確"


def describe_validation_errors(errors: Sequence[Any]) -> str:
    messages = list(dict.fromkeys(_describe(error) for error in errors))
    return "；".join(messages[:3])


def install_error_handlers(app: FastAPI) -> None:
    @app.exception_handler(AppError)
    async def handle_app_error(_: Request, exc: AppError) -> JSONResponse:
        return JSONResponse(
            status_code=exc.status_code,
            content={"detail": exc.detail, "code": exc.code},
            headers=exc.headers,
        )

    @app.exception_handler(RequestValidationError)
    async def handle_validation_error(_: Request, exc: RequestValidationError) -> JSONResponse:
        errors = [
            {"field": ".".join(str(part) for part in error["loc"][1:]), "type": error["type"]}
            for error in exc.errors()
        ]
        return JSONResponse(
            status_code=HTTPStatus.UNPROCESSABLE_ENTITY,
            content={
                "detail": describe_validation_errors(exc.errors()),
                "code": "validation_error",
                "errors": errors,
            },
        )


def internal_error_response() -> JSONResponse:
    return JSONResponse(
        status_code=HTTPStatus.INTERNAL_SERVER_ERROR,
        content={
            "detail": "伺服器發生錯誤，請稍後再試",
            "code": "internal_error",
            "request_id": request_id_var.get(),
        },
    )
