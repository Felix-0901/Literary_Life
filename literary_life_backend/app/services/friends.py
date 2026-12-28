from sqlalchemy import ColumnElement, and_, case, func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.errors import BadRequest, NotFound
from app.models import Friend, Notification, User
from app.schemas.social import FriendResponse, UserSearchResult


def escape_like(value: str) -> str:
    return value.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


def _other_party(user_id: int) -> ColumnElement[int]:
    return case((Friend.requester_id == user_id, Friend.addressee_id), else_=Friend.requester_id)


def _describe(friend: Friend, user_id: int, nickname: str) -> FriendResponse:
    response = FriendResponse.model_validate(friend)
    response.user_id = user_id
    response.friend_id = (
        friend.addressee_id if friend.requester_id == user_id else friend.requester_id
    )
    response.friend_nickname = nickname
    return response


def send_request(db: Session, user: User, addressee_id: int) -> FriendResponse:
    if addressee_id == user.id:
        raise BadRequest("不能加自己為好友")
    addressee = db.get(User, addressee_id)
    if addressee is None:
        raise NotFound("找不到此使用者")

    friend = Friend(requester_id=user.id, addressee_id=addressee_id)
    db.add_all(
        [
            friend,
            Notification(
                user_id=addressee_id,
                type="friend_request",
                title="新的好友邀請",
                body=f"{user.nickname} 想加你為好友",
            ),
        ]
    )
    try:
        db.commit()
    except IntegrityError as error:
        raise BadRequest("已經是好友或已發送邀請") from error
    return _describe(friend, user.id, addressee.nickname)


def _list(db: Session, user_id: int, *conditions: ColumnElement[bool]) -> list[FriendResponse]:
    rows = db.execute(
        select(Friend, User.nickname)
        .join(User, User.id == _other_party(user_id))
        .where(*conditions)
        .order_by(Friend.created_at.desc(), Friend.id.desc())
    )
    return [_describe(friend, user_id, nickname) for friend, nickname in rows]


def list_friends(db: Session, user_id: int) -> list[FriendResponse]:
    return _list(
        db,
        user_id,
        or_(Friend.requester_id == user_id, Friend.addressee_id == user_id),
        Friend.status == "accepted",
    )


def list_pending(db: Session, user_id: int) -> list[FriendResponse]:
    return _list(db, user_id, Friend.addressee_id == user_id, Friend.status == "pending")


def accept(db: Session, user: User, request_id: int) -> FriendResponse:
    row = db.execute(
        select(Friend, User.nickname)
        .join(User, User.id == Friend.requester_id)
        .where(Friend.id == request_id, Friend.addressee_id == user.id, Friend.status == "pending")
    ).one_or_none()
    if row is None:
        raise NotFound("找不到此好友邀請")
    friend, requester_nickname = row
    friend.status = "accepted"
    db.add(
        Notification(
            user_id=friend.requester_id,
            type="friend_accepted",
            title="好友邀請已接受",
            body=f"{user.nickname} 已接受你的好友邀請",
        )
    )
    db.commit()
    return _describe(friend, user.id, requester_nickname)


def remove(db: Session, user_id: int, friendship_id: int) -> None:
    """婉拒邀請、收回邀請或解除好友，三者都是移除同一段關係。"""
    friend = db.scalar(
        select(Friend).where(
            Friend.id == friendship_id,
            or_(Friend.requester_id == user_id, Friend.addressee_id == user_id),
        )
    )
    if friend is None:
        raise NotFound("找不到這段好友關係")
    db.delete(friend)
    db.commit()


def search_users(db: Session, user_id: int, text: str) -> list[UserSearchResult]:
    """用使用者編號（精確）、暱稱（部分符合）或 email（必須完整）尋找使用者。

    結果不含 email：知道某人暱稱，不應該就能取得他的信箱。
    """
    text = text.strip()
    code = text.removeprefix("#")
    if len(code) == 6 and code.isascii() and code.isdigit():
        condition = User.user_code == code
    elif "@" in text:
        condition = func.lower(User.email) == text.lower()
    else:
        condition = User.nickname.ilike(f"%{escape_like(text)}%", escape="\\")

    rows = db.execute(
        select(User, Friend)
        .outerjoin(
            Friend,
            or_(
                and_(Friend.requester_id == user_id, Friend.addressee_id == User.id),
                and_(Friend.addressee_id == user_id, Friend.requester_id == User.id),
            ),
        )
        .where(User.id != user_id, condition)
        .order_by(User.nickname, User.id)
        .limit(20)
    )
    results = []
    for user, friend in rows:
        if friend is None:
            relationship = "none"
        elif friend.status == "accepted":
            relationship = "friends"
        else:
            relationship = "requested" if friend.requester_id == user_id else "incoming"
        results.append(
            UserSearchResult(
                id=user.id,
                nickname=user.nickname,
                user_code=user.user_code,
                bio=user.bio,
                relationship=relationship,
            )
        )
    return results
