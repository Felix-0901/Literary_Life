from typing import Annotated

from fastapi import APIRouter, Depends, Header, Request

from app.api.deps import CurrentSessionId, CurrentUser, Db, client_ip, limit_by_ip, limit_by_user
from app.core.config import get_settings
from app.core.rate_limit import limiter
from app.models import User
from app.schemas.auth import (
    AccountDeletion,
    LoginRequest,
    PasswordChange,
    ProfileStats,
    ProfileUpdate,
    RefreshRequest,
    RegisterRequest,
    TokenResponse,
    UserResponse,
)
from app.schemas.common import Message
from app.services import auth as service

router = APIRouter(prefix="/api/auth", tags=["帳號"])

UserAgent = Annotated[str, Header()]
TOO_MANY = "嘗試次數過多，請稍後再試"


def _token_response(user: User, tokens: service.IssuedTokens) -> TokenResponse:
    return TokenResponse(
        access_token=tokens.access_token,
        expires_in=tokens.expires_in,
        refresh_token=tokens.refresh_token,
        user=UserResponse.model_validate(user),
    )


@router.post(
    "/register",
    status_code=201,
    dependencies=[Depends(limit_by_ip("register", limit=30, window=3600, message=TOO_MANY))],
)
def register(data: RegisterRequest, db: Db, user_agent: UserAgent = "") -> TokenResponse:
    if data.password != data.confirm_password:
        raise service.BadRequest("密碼不一致")
    user = service.register(db, nickname=data.nickname, email=data.email, password=data.password)
    return _token_response(
        user,
        service.start_session(
            db, user, issue_refresh_token=data.issue_refresh_token, user_agent=user_agent
        ),
    )


@router.post(
    "/login",
    dependencies=[Depends(limit_by_ip("login", limit=100, window=300, message=TOO_MANY))],
)
def login(
    data: LoginRequest, request: Request, db: Db, user_agent: UserAgent = ""
) -> TokenResponse:
    # 除了來源 IP 的總量，也限制同一來源對同一帳號的嘗試次數，防止猜密碼。
    if get_settings().RATE_LIMIT_ENABLED:
        limiter.check(
            f"login:{client_ip(request)}:{data.email.lower()}",
            limit=10,
            window=300,
            message=TOO_MANY,
        )
    user = service.login(db, email=data.email, password=data.password)
    return _token_response(
        user,
        service.start_session(
            db, user, issue_refresh_token=data.issue_refresh_token, user_agent=user_agent
        ),
    )


@router.post(
    "/refresh",
    dependencies=[Depends(limit_by_ip("refresh", limit=300, window=300, message=TOO_MANY))],
)
def refresh(data: RefreshRequest, db: Db) -> TokenResponse:
    """以 refresh token 換一組新的 token；舊的 refresh token 隨即失效。"""
    return _token_response(*service.refresh_session(db, data.refresh_token))


@router.post("/logout")
def logout(user: CurrentUser, session_id: CurrentSessionId, db: Db) -> Message:
    if session_id is not None:
        service.revoke_sessions(db, user.id, only=session_id)
        db.commit()
    return Message(message="已登出")


@router.post("/logout-all")
def logout_all(user: CurrentUser, db: Db) -> Message:
    service.revoke_sessions(db, user.id)
    db.commit()
    return Message(message="已登出所有裝置")


@router.put(
    "/password",
    dependencies=[Depends(limit_by_user("password", limit=10, window=900, message=TOO_MANY))],
)
def change_password(
    data: PasswordChange, user: CurrentUser, session_id: CurrentSessionId, db: Db
) -> Message:
    service.change_password(
        db,
        user,
        current_password=data.current_password,
        new_password=data.new_password,
        session_id=session_id,
    )
    return Message(message="密碼已更新，其他裝置已登出")


@router.get("/me", response_model=UserResponse)
def get_me(user: CurrentUser) -> User:
    return user


@router.put("/me", response_model=UserResponse)
def update_me(data: ProfileUpdate, user: CurrentUser, db: Db) -> User:
    if data.nickname is not None:
        user.nickname = data.nickname
    if data.bio is not None:
        user.bio = data.bio
    db.commit()
    return user


@router.get("/me/stats")
def get_my_stats(user: CurrentUser, db: Db) -> ProfileStats:
    return service.profile_stats(db, user.id)


@router.post(
    "/me/delete",
    status_code=204,
    dependencies=[Depends(limit_by_user("password", limit=10, window=900, message=TOO_MANY))],
)
def delete_me(data: AccountDeletion, user: CurrentUser, db: Db) -> None:
    """永久刪除帳號。需要再次輸入密碼，因此使用 POST 而不是沒有內容的 DELETE。"""
    service.delete_account(db, user, password=data.password)
