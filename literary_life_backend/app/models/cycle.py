from datetime import date

from sqlalchemy import Index, String, text
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.models.base import CreatedAt, IntPk, UserFk


class WritingCycle(CreatedAt, Base):
    __tablename__ = "writing_cycles"
    __table_args__ = (
        # 同一個人同時只能有一個進行中的週期；由資料庫保證，連點兩下也不會重複建立。
        Index(
            "uq_writing_cycles_active_per_user",
            "user_id",
            unique=True,
            postgresql_where=text("status = 'active'"),
        ),
    )

    id: Mapped[IntPk]
    user_id: Mapped[UserFk]
    cycle_type: Mapped[int] = mapped_column(default=7, server_default="7")  # 天數
    start_date: Mapped[date]
    end_date: Mapped[date]
    # active, completed
    status: Mapped[str] = mapped_column(String(20), default="active", server_default="active")
