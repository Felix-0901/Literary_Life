from datetime import datetime

from sqlalchemy import DateTime, ForeignKey, Index, String, Text, func
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.models.base import CreatedAt, IntPk, UserFk


class InspirationLog(CreatedAt, Base):
    __tablename__ = "inspiration_logs"
    __table_args__ = (Index("ix_inspiration_logs_user_id_event_time", "user_id", "event_time"),)

    id: Mapped[IntPk]
    user_id: Mapped[UserFk]
    cycle_id: Mapped[int | None] = mapped_column(
        ForeignKey("writing_cycles.id", ondelete="SET NULL"), index=True
    )
    event_time: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    location: Mapped[str] = mapped_column(String(200), default="", server_default="")
    object_or_event: Mapped[str] = mapped_column(String(500), default="", server_default="")
    detail_text: Mapped[str] = mapped_column(Text, default="", server_default="")
    feeling: Mapped[str] = mapped_column(String(200), default="", server_default="")
    keywords: Mapped[str] = mapped_column(String(500), default="", server_default="")
