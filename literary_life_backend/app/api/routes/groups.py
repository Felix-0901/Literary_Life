from fastapi import APIRouter, Depends

from app.api.deps import CurrentUser, Db, Limit, Skip, limit_by_user
from app.schemas.common import Message, RowId
from app.schemas.social import (
    GroupCreate,
    GroupJoin,
    GroupJoined,
    GroupMemberAdd,
    GroupMemberResponse,
    GroupResponse,
)
from app.schemas.work import WorkResponse
from app.services import groups as service

router = APIRouter(prefix="/api/groups", tags=["群組"])


@router.post("/", status_code=201)
def create_group(data: GroupCreate, user: CurrentUser, db: Db) -> GroupResponse:
    return service.create_group(db, user.id, data.name, data.description or "")


@router.get("/")
def list_groups(user: CurrentUser, db: Db) -> list[GroupResponse]:
    return service.list_groups(db, user.id)


@router.post(
    "/join",
    status_code=201,
    dependencies=[
        # 群組代碼只有 6 碼，限制嘗試次數才不會被逐一猜出。
        Depends(
            limit_by_user("join-group", limit=20, window=600, message="嘗試次數過多，請稍後再試")
        )
    ],
)
def join_group_by_code(data: GroupJoin, user: CurrentUser, db: Db) -> GroupJoined:
    group_id = service.join_by_code(db, user.id, data.invite_code)
    return GroupJoined(message="成功加入群組", group_id=group_id)


@router.post("/{group_id}/members", status_code=201)
def add_member(group_id: RowId, data: GroupMemberAdd, user: CurrentUser, db: Db) -> Message:
    service.add_member(db, user.id, group_id, data.user_id)
    return Message(message="成員已新增")


@router.get("/{group_id}/members")
def get_group_members(group_id: RowId, user: CurrentUser, db: Db) -> list[GroupMemberResponse]:
    return service.list_members(db, user.id, group_id)


@router.post("/{group_id}/leave", status_code=204)
def leave_group(group_id: RowId, user: CurrentUser, db: Db) -> None:
    service.leave_group(db, user.id, group_id)


@router.get("/{group_id}/works")
def get_group_works(
    group_id: RowId, user: CurrentUser, db: Db, skip: Skip = 0, limit: Limit = 50
) -> list[WorkResponse]:
    return service.list_group_works(db, user.id, group_id, skip=skip, limit=limit)
