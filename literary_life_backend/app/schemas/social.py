from datetime import datetime
from typing import Annotated, Literal

from pydantic import BaseModel, Field

from app.schemas.common import ApiModel, RowId, Text


class FriendRequest(BaseModel):
    addressee_id: RowId


class FriendResponse(ApiModel):
    id: int
    requester_id: int
    addressee_id: int
    user_id: int | None = None
    friend_id: int | None = None
    status: str
    created_at: datetime
    friend_nickname: str | None = None


class UserSearchResult(BaseModel):
    id: int
    nickname: str
    user_code: str
    bio: str
    relationship: Literal["none", "requested", "incoming", "friends"]


class GroupCreate(BaseModel):
    name: Annotated[Text, Field(min_length=1, max_length=100)]
    description: Annotated[Text, Field(max_length=500)] | None = ""


class GroupMemberAdd(BaseModel):
    user_id: RowId


class GroupJoin(BaseModel):
    invite_code: Annotated[Text, Field(min_length=1, max_length=10)]


class GroupJoined(BaseModel):
    message: str
    group_id: int


class GroupResponse(ApiModel):
    id: int
    name: str
    description: str
    invite_code: str
    owner_id: int
    created_at: datetime
    member_count: int = 0


class GroupMemberResponse(BaseModel):
    user_id: int
    nickname: str
    role: str
