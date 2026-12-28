from datetime import datetime
from typing import Annotated

from pydantic import BaseModel, Field

from app.schemas.common import ApiModel, RowId, Text

Location = Annotated[Text, Field(max_length=200)]
Subject = Annotated[Text, Field(max_length=500)]
Detail = Annotated[Text, Field(max_length=10_000)]
Feeling = Annotated[Text, Field(max_length=200)]
Keywords = Annotated[Text, Field(max_length=500)]


class InspirationCreate(BaseModel):
    cycle_id: RowId | None = None
    event_time: datetime | None = None
    location: Location | None = ""
    object_or_event: Subject | None = ""
    detail_text: Detail | None = ""
    feeling: Feeling | None = ""
    keywords: Keywords | None = ""


class InspirationUpdate(BaseModel):
    event_time: datetime | None = None
    location: Location | None = None
    object_or_event: Subject | None = None
    detail_text: Detail | None = None
    feeling: Feeling | None = None
    keywords: Keywords | None = None


class InspirationResponse(ApiModel):
    id: int
    user_id: int
    cycle_id: int | None
    event_time: datetime
    location: str
    object_or_event: str
    detail_text: str
    feeling: str
    keywords: str
    created_at: datetime
