from typing import Annotated

from fastapi import APIRouter, Depends, Query

from app.api.deps import CurrentUser, Db, limit_by_user
from app.schemas.common import RowId, Text
from app.schemas.social import FriendRequest, FriendResponse, UserSearchResult
from app.services import friends as service

router = APIRouter(prefix="/api/friends", tags=["好友"])


@router.post(
    "/request",
    status_code=201,
    dependencies=[
        Depends(
            limit_by_user("friend-request", limit=60, window=3600, message="邀請太頻繁，請稍後再試")
        )
    ],
)
def send_friend_request(data: FriendRequest, user: CurrentUser, db: Db) -> FriendResponse:
    return service.send_request(db, user, data.addressee_id)


@router.get("/")
def list_friends(user: CurrentUser, db: Db) -> list[FriendResponse]:
    return service.list_friends(db, user.id)


@router.get("/pending")
def list_pending_requests(user: CurrentUser, db: Db) -> list[FriendResponse]:
    return service.list_pending(db, user.id)


@router.put("/{request_id}/accept")
def accept_friend_request(request_id: RowId, user: CurrentUser, db: Db) -> FriendResponse:
    return service.accept(db, user, request_id)


@router.delete("/{friendship_id}", status_code=204)
def remove_friend(friendship_id: RowId, user: CurrentUser, db: Db) -> None:
    """婉拒邀請、收回自己送出的邀請，或解除好友關係。"""
    service.remove(db, user.id, friendship_id)


@router.get(
    "/search",
    dependencies=[
        Depends(limit_by_user("search", limit=60, window=60, message="搜尋太頻繁，請稍後再試"))
    ],
)
def search_users(
    q: Annotated[Text, Query(min_length=1, max_length=255)], user: CurrentUser, db: Db
) -> list[UserSearchResult]:
    return service.search_users(db, user.id, q)
