from sqlalchemy import ForeignKey, Index, String, Text, UniqueConstraint, false, text
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.models.base import CreatedAt, IntPk, Timestamps, UserFk, WorkFk


class LiteraryWork(Timestamps, Base):
    __tablename__ = "literary_works"
    __table_args__ = (
        Index("ix_literary_works_user_id_created_at", "user_id", "created_at"),
        Index(
            "ix_literary_works_published_created_at",
            "created_at",
            postgresql_where=text("is_published"),
        ),
    )

    id: Mapped[IntPk]
    user_id: Mapped[UserFk]
    # 開始寫作時所在的週期
    cycle_id: Mapped[int | None] = mapped_column(
        ForeignKey("writing_cycles.id", ondelete="SET NULL"), index=True
    )
    # 作者標記「這篇是哪個週期的成果」
    completed_cycle_id: Mapped[int | None] = mapped_column(
        ForeignKey("writing_cycles.id", ondelete="SET NULL"), index=True
    )
    title: Mapped[str] = mapped_column(String(200))
    work_type: Mapped[str] = mapped_column(
        String(20), default="literary", server_default="literary", index=True
    )  # literary, life
    genre: Mapped[str] = mapped_column(String(50), default="散文", server_default="散文")
    content: Mapped[str] = mapped_column(Text)
    hashtags: Mapped[str] = mapped_column(String(1000), default="", server_default="")
    is_published: Mapped[bool] = mapped_column(default=False, server_default=false())
    # private, friends, group, public
    visibility: Mapped[str] = mapped_column(String(20), default="private", server_default="private")


class WorkInspirationLink(CreatedAt, Base):
    __tablename__ = "work_inspiration_links"
    __table_args__ = (UniqueConstraint("work_id", "inspiration_id", name="uq_work_inspiration"),)

    id: Mapped[IntPk]
    work_id: Mapped[WorkFk]
    inspiration_id: Mapped[int] = mapped_column(
        ForeignKey("inspiration_logs.id", ondelete="CASCADE"), index=True
    )


class WorkBookmark(CreatedAt, Base):
    __tablename__ = "work_bookmarks"
    __table_args__ = (UniqueConstraint("user_id", "work_id", name="uq_work_bookmarks"),)

    id: Mapped[IntPk]
    user_id: Mapped[UserFk]
    work_id: Mapped[WorkFk]


class WorkShare(CreatedAt, Base):
    __tablename__ = "work_shares"
    __table_args__ = (Index("ix_work_shares_target", "target_type", "target_id"),)

    id: Mapped[IntPk]
    work_id: Mapped[WorkFk]
    target_type: Mapped[str] = mapped_column(String(20))  # friend, group, public
    target_id: Mapped[int | None]  # friend 為 user id，group 為 group id，public 為空
    # 3.0 之前的分享沒有記錄是誰分享的，保持為空。
    shared_by_id: Mapped[int | None] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    message: Mapped[str] = mapped_column(String(500), default="", server_default="")


class Response(CreatedAt, Base):
    __tablename__ = "responses"

    id: Mapped[IntPk]
    work_id: Mapped[WorkFk]
    user_id: Mapped[UserFk]
    content: Mapped[str] = mapped_column(Text)
