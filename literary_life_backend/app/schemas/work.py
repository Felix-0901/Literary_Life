from datetime import date, datetime
from typing import Annotated, Literal

from pydantic import BaseModel, Field

from app.schemas.common import ApiModel, RowId, Text, WorkType

Title = Annotated[Text, Field(min_length=1, max_length=200)]
Genre = Annotated[Text, Field(min_length=1, max_length=50)]
Hashtags = Annotated[Text, Field(max_length=1000)]
InspirationIds = Annotated[list[RowId], Field(max_length=100)]
# 內文不去除頭尾空白：新詩的縮排與空行是作品的一部分。
Content = Annotated[str, Field(min_length=1, max_length=100_000)]
Visibility = Literal["private", "friends", "group", "public"]


class WorkCreate(BaseModel):
    cycle_id: RowId | None = None
    completed_cycle_id: RowId | None = None
    title: Title
    work_type: WorkType = "literary"
    genre: Genre = "散文"
    content: Content
    visibility: Visibility = "private"
    hashtags: Hashtags = ""
    inspiration_ids: InspirationIds = Field(default_factory=list)


class WorkUpdate(BaseModel):
    title: Title | None = None
    work_type: WorkType | None = None
    genre: Genre | None = None
    content: Content | None = None
    visibility: Visibility | None = None
    completed_cycle_id: RowId | None = None
    hashtags: Hashtags | None = None
    inspiration_ids: InspirationIds | None = None


class WorkResponse(ApiModel):
    id: int
    user_id: int
    cycle_id: int | None
    completed_cycle_id: int | None = None
    title: str
    work_type: str
    genre: str
    content: str
    is_published: bool
    visibility: str
    hashtags: str = ""
    created_at: datetime
    updated_at: datetime
    author_nickname: str | None = None
    response_count: int = 0
    is_bookmarked: bool = False
    completed_cycle_start_date: date | None = None
    completed_cycle_end_date: date | None = None
    completed_cycle_type: int | None = None
    completed_cycle_status: str | None = None
    inspiration_ids: list[int] = Field(default_factory=list)


class BookmarkState(BaseModel):
    work_id: int
    is_bookmarked: bool


class ResponseCreate(BaseModel):
    work_id: RowId
    content: Annotated[Text, Field(min_length=1, max_length=5000)]


class ResponseOut(ApiModel):
    id: int
    work_id: int
    user_id: int
    content: str
    created_at: datetime
    author_nickname: str | None = None
