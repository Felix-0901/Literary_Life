from datetime import datetime
from typing import Annotated, Literal

from pydantic import BaseModel, Field

from app.schemas.common import ApiModel, RowId, Text


class ShareCreate(BaseModel):
    work_id: RowId
    target_type: Literal["friend", "group", "public"]
    target_id: RowId | None = None
    target_ids: Annotated[list[RowId], Field(max_length=200)] = Field(default_factory=list)
    message: Annotated[Text, Field(max_length=500)] | None = ""


class ShareResponse(ApiModel):
    id: int
    work_id: int
    target_type: str
    target_id: int | None
    message: str
    created_at: datetime


class ShareFeedItem(BaseModel):
    id: int
    work_id: int
    target_type: str
    target_id: int | None
    message: str
    created_at: datetime
    work_title: str
    work_content: str
    work_genre: str
    work_type: str
    work_hashtags: str
    work_is_published: bool
    author_id: int
    author_nickname: str
    shared_by_nickname: str | None
    response_count: int
    is_bookmarked: bool
