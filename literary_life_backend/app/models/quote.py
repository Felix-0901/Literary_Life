from sqlalchemy import ForeignKey, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.models.base import CreatedAt, IntPk, UserFk


class Quote(CreatedAt, Base):
    __tablename__ = "quotes"

    id: Mapped[IntPk]
    content: Mapped[str] = mapped_column(String(1000))
    author: Mapped[str] = mapped_column(String(100), default="佚名", server_default="佚名")
    source: Mapped[str] = mapped_column(String(200), default="", server_default="")
    category: Mapped[str] = mapped_column(String(50), default="文學", server_default="文學")


class QuoteFavorite(CreatedAt, Base):
    __tablename__ = "quote_favorites"
    __table_args__ = (UniqueConstraint("user_id", "quote_id", name="uq_quote_favorites"),)

    id: Mapped[IntPk]
    user_id: Mapped[UserFk]
    quote_id: Mapped[int] = mapped_column(ForeignKey("quotes.id", ondelete="CASCADE"), index=True)
