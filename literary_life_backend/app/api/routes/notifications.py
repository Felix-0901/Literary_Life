from fastapi import APIRouter
from sqlalchemy import func, select, update

from app.api.deps import CurrentUser, Db, Limit, Skip
from app.models import Notification
from app.schemas.common import Message, RowId
from app.schemas.system import NotificationResponse, UnreadCount

router = APIRouter(prefix="/api/notifications", tags=["通知"])


@router.get("/", response_model=list[NotificationResponse])
def get_notifications(
    user: CurrentUser, db: Db, skip: Skip = 0, limit: Limit = 50
) -> list[Notification]:
    return list(
        db.scalars(
            select(Notification)
            .where(Notification.user_id == user.id)
            .order_by(Notification.created_at.desc(), Notification.id.desc())
            .offset(skip)
            .limit(limit)
        )
    )


@router.get("/unread-count")
def get_unread_count(user: CurrentUser, db: Db) -> UnreadCount:
    """給 App 定時輪詢用；只回傳數字，不必每次都下載整份通知。"""
    unread = db.scalar(
        select(func.count(Notification.id)).where(
            Notification.user_id == user.id, Notification.is_read.is_(False)
        )
    )
    return UnreadCount(unread=unread or 0)


@router.put("/read-all")
def mark_all_as_read(user: CurrentUser, db: Db) -> Message:
    db.execute(
        update(Notification)
        .where(Notification.user_id == user.id, Notification.is_read.is_(False))
        .values(is_read=True)
    )
    db.commit()
    return Message(message="全部已讀")


@router.put("/{notification_id}/read")
def mark_as_read(notification_id: RowId, user: CurrentUser, db: Db) -> Message:
    db.execute(
        update(Notification)
        .where(Notification.id == notification_id, Notification.user_id == user.id)
        .values(is_read=True)
    )
    db.commit()
    return Message(message="已讀")
