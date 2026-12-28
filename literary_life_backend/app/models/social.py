from sqlalchemy import ForeignKey, Index, String, UniqueConstraint, func
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.models.base import CreatedAt, IntPk, UserFk


class Friend(CreatedAt, Base):
    __tablename__ = "friends"

    id: Mapped[IntPk]
    requester_id: Mapped[UserFk]
    addressee_id: Mapped[UserFk]
    # pending, accepted
    status: Mapped[str] = mapped_column(String(20), default="pending", server_default="pending")


# A 加 B 與 B 加 A 是同一段關係，不分方向只能有一列。
Index(
    "uq_friends_pair",
    func.least(Friend.requester_id, Friend.addressee_id),
    func.greatest(Friend.requester_id, Friend.addressee_id),
    unique=True,
)


class Group(CreatedAt, Base):
    __tablename__ = "groups"

    id: Mapped[IntPk]
    name: Mapped[str] = mapped_column(String(100))
    description: Mapped[str] = mapped_column(String(500), default="", server_default="")
    invite_code: Mapped[str] = mapped_column(String(10), unique=True, index=True)
    owner_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)


class GroupMember(CreatedAt, Base):
    __tablename__ = "group_members"
    __table_args__ = (UniqueConstraint("group_id", "user_id", name="uq_group_members"),)

    id: Mapped[IntPk]
    group_id: Mapped[int] = mapped_column(ForeignKey("groups.id", ondelete="CASCADE"), index=True)
    user_id: Mapped[UserFk]
    # owner, member
    role: Mapped[str] = mapped_column(String(20), default="member", server_default="member")
