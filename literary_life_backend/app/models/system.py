from datetime import datetime

from sqlalchemy import DateTime, ForeignKey, Index, String, Text, false, text, true
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.models.base import CreatedAt, IntPk, Timestamps, UserFk


class Notification(CreatedAt, Base):
    __tablename__ = "notifications"
    __table_args__ = (
        Index("ix_notifications_user_id_created_at", "user_id", "created_at"),
        Index("ix_notifications_unread", "user_id", postgresql_where=text("NOT is_read")),
    )

    id: Mapped[IntPk]
    user_id: Mapped[UserFk]
    type: Mapped[str] = mapped_column(
        String(50)
    )  # friend_request, friend_accepted, share, response
    title: Mapped[str] = mapped_column(String(200))
    body: Mapped[str] = mapped_column(String(500), default="", server_default="")
    related_work_id: Mapped[int | None] = mapped_column(
        ForeignKey(
            "literary_works.id",
            name="fk_notifications_related_work_id_literary_works",
            ondelete="CASCADE",
        ),
        index=True,
    )
    is_read: Mapped[bool] = mapped_column(default=False, server_default=false())


class Announcement(Timestamps, Base):
    __tablename__ = "announcements"
    __table_args__ = (Index("ix_announcements_updated_at", "updated_at"),)

    id: Mapped[IntPk]
    title: Mapped[str] = mapped_column(String(200), default="", server_default="")
    content: Mapped[str] = mapped_column(Text, default="", server_default="")
    is_active: Mapped[bool] = mapped_column(default=True, server_default=true(), index=True)
    starts_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), index=True)
    ends_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), index=True)


class MaintenanceConfig(Timestamps, Base):
    __tablename__ = "maintenance_configs"
    __table_args__ = (Index("ix_maintenance_configs_updated_at", "updated_at"),)

    id: Mapped[IntPk]
    is_active: Mapped[bool] = mapped_column(default=False, server_default=false(), index=True)
    message: Mapped[str] = mapped_column(Text, default="", server_default="")
    starts_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), index=True)
    ends_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), index=True)
