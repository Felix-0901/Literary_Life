from typing import Annotated

from fastapi import APIRouter, Query
from sqlalchemy import delete

from app.api.deps import CurrentUser, Db, Limit, OptionalUserId, Skip
from app.models import QuoteFavorite
from app.schemas.common import RowId
from app.schemas.quote import QuoteResponse
from app.services import quotes as service

router = APIRouter(prefix="/api/quotes", tags=["每日一句"])


@router.get("/daily")
def get_daily_quote(db: Db, user_id: OptionalUserId) -> QuoteResponse:
    return service.daily_quote(db, user_id)


@router.get("/random")
def get_random_quote(
    db: Db, user_id: OptionalUserId, exclude: Annotated[RowId | None, Query()] = None
) -> QuoteResponse:
    return service.random_quote(db, user_id, exclude=exclude)


@router.get("/favorites")
def list_favorite_quotes(
    user: CurrentUser, db: Db, skip: Skip = 0, limit: Limit = 50
) -> list[QuoteResponse]:
    return service.list_favorites(db, user.id, skip=skip, limit=limit)


@router.put("/{quote_id}/favorite", status_code=204)
def favorite_quote(quote_id: RowId, user: CurrentUser, db: Db) -> None:
    service.add_favorite(db, user.id, quote_id)


@router.delete("/{quote_id}/favorite", status_code=204)
def unfavorite_quote(quote_id: RowId, user: CurrentUser, db: Db) -> None:
    db.execute(
        delete(QuoteFavorite).where(
            QuoteFavorite.quote_id == quote_id, QuoteFavorite.user_id == user.id
        )
    )
    db.commit()
