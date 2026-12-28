from datetime import datetime

from sqlalchemy import DateTime, Index, String, func
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.models.base import CreatedAt, IntPk, UserFk


class User(CreatedAt, Base):
    __tablename__ = "users"

    id: Mapped[IntPk]
    nickname: Mapped[str] = mapped_column(String(50))
    email: Mapped[str] = mapped_column(String(255), unique=True, index=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    user_code: Mapped[str] = mapped_column(String(6), unique=True, index=True)
    bio: Mapped[str] = mapped_column(String(500), default="", server_default="")


# 2.x 的註冊沒有統一 email 大小寫，既有資料可能同時存在 A@x 與 a@x，
# 因此只建立查詢用的索引，不加 unique。
Index("ix_users_email_lower", func.lower(User.email))


class AuthSession(CreatedAt, Base):
    """一次登入（一台裝置）。撤銷這一列，該裝置的 token 就立刻失效。"""

    __tablename__ = "auth_sessions"

    id: Mapped[str] = mapped_column(String(32), primary_key=True)
    user_id: Mapped[UserFk]
    # 舊版 App 不支援換發，這兩欄為空。
    refresh_token_hash: Mapped[str | None] = mapped_column(String(64), unique=True)
    previous_token_hash: Mapped[str | None] = mapped_column(String(64), index=True)
    rotated_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    user_agent: Mapped[str] = mapped_column(String(200), default="", server_default="")
