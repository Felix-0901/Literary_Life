from datetime import datetime
from typing import Annotated

from pydantic import BaseModel, EmailStr, Field

from app.schemas.common import ApiModel, Text

Nickname = Annotated[Text, Field(min_length=1, max_length=50)]
NewPassword = Annotated[str, Field(min_length=8, max_length=128)]
# 既有帳號可能用舊規則（6 碼）註冊，登入時不能拿新規則擋人。
ExistingPassword = Annotated[str, Field(min_length=1, max_length=1024)]


class SessionRequest(BaseModel):
    # 3.x App 會帶 true，換取短效 access token 與可換發的 refresh token；
    # 2.x App 不帶這個欄位，維持單一長效 token。
    issue_refresh_token: bool = False


class RegisterRequest(SessionRequest):
    nickname: Nickname
    email: EmailStr
    # 已安裝的 2.x App 允許 6 碼密碼，後端維持相容；3.x App 的表單要求 8 碼。
    password: Annotated[str, Field(min_length=6, max_length=128)]
    confirm_password: str


class LoginRequest(SessionRequest):
    email: EmailStr
    password: ExistingPassword


class RefreshRequest(BaseModel):
    refresh_token: Annotated[str, Field(min_length=1, max_length=200)]


class PasswordChange(BaseModel):
    current_password: ExistingPassword
    new_password: NewPassword


class AccountDeletion(BaseModel):
    password: ExistingPassword


class ProfileUpdate(BaseModel):
    nickname: Nickname | None = None
    bio: Annotated[Text, Field(max_length=500)] | None = None


class UserResponse(ApiModel):
    id: int
    nickname: str
    email: str
    user_code: str
    bio: str
    created_at: datetime


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"  # noqa: S105
    expires_in: int
    refresh_token: str | None = None
    user: UserResponse


class ProfileStats(BaseModel):
    works: int
    published_works: int
    cycles: int
    inspirations: int
    bookmarks: int
