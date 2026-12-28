from datetime import datetime

from pydantic import BaseModel

from app.schemas.common import ApiModel


class NotificationResponse(ApiModel):
    id: int
    user_id: int
    type: str
    title: str
    body: str
    related_work_id: int | None = None
    is_read: bool
    created_at: datetime


class UnreadCount(BaseModel):
    unread: int


class AnnouncementResponse(ApiModel):
    id: int
    title: str
    content: str
    is_active: bool
    starts_at: datetime | None = None
    ends_at: datetime | None = None
    created_at: datetime | None = None
    updated_at: datetime | None = None


class MaintenanceStatusResponse(ApiModel):
    is_active: bool
    message: str = ""
    starts_at: datetime | None = None
    ends_at: datetime | None = None
