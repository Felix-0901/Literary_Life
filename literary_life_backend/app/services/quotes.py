import json
from functools import lru_cache
from pathlib import Path
from typing import TypedDict

from sqlalchemy import exists, func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app.core.clock import today
from app.core.errors import NotFound
from app.models import Quote, QuoteFavorite
from app.schemas.quote import QuoteResponse

QUOTES_FILE = Path(__file__).resolve().parent.parent / "data" / "quotes.json"


class QuoteSeed(TypedDict):
    content: str
    author: str
    source: str
    category: str


@lru_cache
def load_quote_seeds() -> tuple[QuoteSeed, ...]:
    return tuple(json.loads(QUOTES_FILE.read_text(encoding="utf-8")))


def seed_quotes(db: Session) -> int:
    """資料表是空的時候放入內建句子；只要有任何一筆就不動，尊重管理者自己維護的內容。"""
    if db.scalar(select(Quote.id).limit(1)) is not None:
        return 0
    seeds = load_quote_seeds()
    db.add_all(Quote(**seed) for seed in seeds)
    db.commit()
    return len(seeds)


def _describe(quote: Quote, *, is_favorite: bool) -> QuoteResponse:
    response = QuoteResponse.model_validate(quote)
    response.is_favorite = is_favorite
    return response


def is_favorite(db: Session, quote_id: int, user_id: int | None) -> bool:
    if user_id is None:
        return False
    return (
        db.scalar(
            select(QuoteFavorite.id).where(
                QuoteFavorite.quote_id == quote_id, QuoteFavorite.user_id == user_id
            )
        )
        is not None
    )


def daily_quote(db: Session, user_id: int | None) -> QuoteResponse:
    """同一天、所有人看到同一句；隔天換下一句。"""
    total = db.scalar(select(func.count(Quote.id))) or 0
    if total == 0:
        raise NotFound("目前沒有句子")
    quote = db.scalars(
        select(Quote).order_by(Quote.id).offset(today().toordinal() % total).limit(1)
    ).one()
    return _describe(quote, is_favorite=is_favorite(db, quote.id, user_id))


def random_quote(db: Session, user_id: int | None, *, exclude: int | None) -> QuoteResponse:
    query = select(Quote).order_by(func.random()).limit(1)
    quote = db.scalar(query.where(Quote.id != exclude)) if exclude else None
    quote = quote or db.scalar(query)
    if quote is None:
        raise NotFound("目前沒有句子")
    return _describe(quote, is_favorite=is_favorite(db, quote.id, user_id))


def list_favorites(db: Session, user_id: int, *, skip: int, limit: int) -> list[QuoteResponse]:
    quotes = db.scalars(
        select(Quote)
        .join(QuoteFavorite, QuoteFavorite.quote_id == Quote.id)
        .where(QuoteFavorite.user_id == user_id)
        .order_by(QuoteFavorite.created_at.desc(), QuoteFavorite.id.desc())
        .offset(skip)
        .limit(limit)
    )
    return [_describe(quote, is_favorite=True) for quote in quotes]


def add_favorite(db: Session, user_id: int, quote_id: int) -> None:
    if not db.scalar(select(exists().where(Quote.id == quote_id))):
        raise NotFound("找不到這個句子")
    db.execute(
        insert(QuoteFavorite).values(user_id=user_id, quote_id=quote_id).on_conflict_do_nothing()
    )
    db.commit()
