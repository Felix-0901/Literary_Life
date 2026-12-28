from collections.abc import Callable
from typing import Annotated

from fastapi import Depends, Query, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.database import SessionLocal, get_db
from app.core.errors import Unauthorized
from app.core.rate_limit import limiter
from app.core.security import AccessClaims
from app.models import User
from app.services.ai.assistant import WritingAssistant
from app.services.auth import authenticate_token
from app.services.speech import Transcriber

bearer = HTTPBearer(auto_error=False, description="登入後取得的 access_token")

Db = Annotated[Session, Depends(get_db)]
Credentials = Annotated[HTTPAuthorizationCredentials | None, Depends(bearer)]


def _identify(db: Db, credentials: Credentials) -> tuple[User, AccessClaims]:
    if credentials is None:
        raise Unauthorized("請先登入")
    return authenticate_token(db, credentials.credentials)


Identity = Annotated[tuple[User, AccessClaims], Depends(_identify)]


def _current_user(identity: Identity) -> User:
    return identity[0]


def _current_session_id(identity: Identity) -> str | None:
    return identity[1].session_id


CurrentUser = Annotated[User, Depends(_current_user)]
CurrentSessionId = Annotated[str | None, Depends(_current_session_id)]


def _optional_user_id(db: Db, credentials: Credentials) -> int | None:
    """公開端點用：有帶有效 token 就能標示個人狀態，沒有或過期則視為訪客。"""
    if credentials is None:
        return None
    try:
        return authenticate_token(db, credentials.credentials)[0].id
    except Unauthorized:
        return None


OptionalUserId = Annotated[int | None, Depends(_optional_user_id)]


def _detached_user_id(credentials: Credentials) -> int:
    """驗證完立刻歸還資料庫連線。

    AI 與語音端點要等外部服務數十秒；若沿用 CurrentUser，整段等待都會佔住一條連線，
    十幾個人同時使用就會耗盡連線池，讓其他 API 一起停擺。
    """
    if credentials is None:
        raise Unauthorized("請先登入")
    with SessionLocal() as db:
        return authenticate_token(db, credentials.credentials)[0].id


DetachedUserId = Annotated[int, Depends(_detached_user_id)]


def client_ip(request: Request) -> str:
    return request.client.host if request.client else "unknown"


def limit_by_ip(scope: str, *, limit: int, window: int, message: str) -> Callable[..., None]:
    def dependency(request: Request) -> None:
        if get_settings().RATE_LIMIT_ENABLED:
            limiter.check(
                f"{scope}:{client_ip(request)}", limit=limit, window=window, message=message
            )

    return dependency


def limit_by_user(scope: str, *, limit: int, window: int, message: str) -> Callable[..., None]:
    def dependency(user: CurrentUser) -> None:
        if get_settings().RATE_LIMIT_ENABLED:
            limiter.check(f"{scope}:{user.id}", limit=limit, window=window, message=message)

    return dependency


def limit_ai_usage(user_id: DetachedUserId) -> None:
    settings = get_settings()
    if settings.RATE_LIMIT_ENABLED:
        limiter.check(
            f"ai:{user_id}",
            limit=settings.AI_REQUESTS_PER_HOUR,
            window=3600,
            message="這個小時的 AI 使用次數已達上限，請稍後再試",
        )


def get_assistant(request: Request) -> WritingAssistant:
    return request.app.state.assistant


def get_transcriber(request: Request) -> Transcriber:
    return request.app.state.transcriber


Assistant = Annotated[WritingAssistant, Depends(get_assistant)]
Speech = Annotated[Transcriber, Depends(get_transcriber)]

Skip = Annotated[int, Query(ge=0, le=100_000)]
Limit = Annotated[int, Query(ge=1, le=100)]
