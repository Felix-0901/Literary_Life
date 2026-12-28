import secrets
import string

from sqlalchemy import case, delete, exists, func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.errors import BadRequest, Forbidden, NotFound
from app.models import Group, GroupMember, LiteraryWork, User, WorkShare
from app.schemas.social import GroupMemberResponse, GroupResponse
from app.schemas.work import WorkResponse
from app.services import works

# 去掉 0/O、1/I 這類抄寫時容易認錯的字元；既有的代碼不受影響。
_CODE_ALPHABET = "".join(
    char for char in string.ascii_uppercase + string.digits if char not in "0O1I"
)


def _new_invite_code() -> str:
    return "".join(secrets.choice(_CODE_ALPHABET) for _ in range(6))


def create_group(db: Session, user_id: int, name: str, description: str) -> GroupResponse:
    for _ in range(10):
        group = Group(
            name=name, description=description, invite_code=_new_invite_code(), owner_id=user_id
        )
        try:
            with db.begin_nested():
                db.add(group)
                db.flush()
                db.add(GroupMember(group_id=group.id, user_id=user_id, role="owner"))
        except IntegrityError:
            continue
        db.commit()
        response = GroupResponse.model_validate(group)
        response.member_count = 1
        return response
    raise RuntimeError("無法產生不重複的群組代碼")


def list_groups(db: Session, user_id: int) -> list[GroupResponse]:
    member_count = (
        select(func.count(GroupMember.id))
        .where(GroupMember.group_id == Group.id)
        .correlate(Group)
        .scalar_subquery()
    )
    rows = db.execute(
        select(Group, member_count)
        .where(
            exists()
            .where(GroupMember.group_id == Group.id, GroupMember.user_id == user_id)
            .correlate(Group)
        )
        .order_by(Group.created_at.desc(), Group.id.desc())
    )
    results = []
    for group, count in rows:
        response = GroupResponse.model_validate(group)
        response.member_count = count
        results.append(response)
    return results


def _get_group(db: Session, group_id: int) -> Group:
    group = db.get(Group, group_id)
    if group is None:
        raise NotFound("找不到此群組")
    return group


def _ensure_member(db: Session, group_id: int, user_id: int) -> None:
    is_member = db.scalar(
        select(GroupMember.id).where(
            GroupMember.group_id == group_id, GroupMember.user_id == user_id
        )
    )
    if is_member is None:
        raise Forbidden("您不是此群組的成員")


def _add_member(db: Session, group_id: int, user_id: int, already_member: str) -> None:
    db.add(GroupMember(group_id=group_id, user_id=user_id, role="member"))
    try:
        db.commit()
    except IntegrityError as error:
        raise BadRequest(already_member) from error


def add_member(db: Session, owner_id: int, group_id: int, user_id: int) -> None:
    if _get_group(db, group_id).owner_id != owner_id:
        raise Forbidden("只有群組擁有者可以新增成員")
    if db.get(User, user_id) is None:
        raise NotFound("找不到此使用者")
    _add_member(db, group_id, user_id, "已經是群組成員")


def join_by_code(db: Session, user_id: int, invite_code: str) -> int:
    group_id = db.scalar(select(Group.id).where(Group.invite_code == invite_code.upper()))
    if group_id is None:
        raise NotFound("無效的群組代碼")
    _add_member(db, group_id, user_id, "您已經是群組成員")
    return group_id


def leave_group(db: Session, user_id: int, group_id: int) -> None:
    if _get_group(db, group_id).owner_id == user_id:
        raise BadRequest("你是這個群組的建立者，無法退出")
    _ensure_member(db, group_id, user_id)
    db.execute(
        delete(GroupMember).where(GroupMember.group_id == group_id, GroupMember.user_id == user_id)
    )
    db.commit()


def list_members(db: Session, user_id: int, group_id: int) -> list[GroupMemberResponse]:
    _ensure_member(db, group_id, user_id)
    rows = db.execute(
        select(GroupMember.user_id, User.nickname, GroupMember.role)
        .join(User, User.id == GroupMember.user_id)
        .where(GroupMember.group_id == group_id)
        .order_by(case((GroupMember.role == "owner", 0), else_=1), GroupMember.id)
    )
    return [
        GroupMemberResponse(user_id=member_id, nickname=nickname, role=role)
        for member_id, nickname, role in rows
    ]


def list_group_works(
    db: Session, user_id: int, group_id: int, *, skip: int, limit: int
) -> list[WorkResponse]:
    _ensure_member(db, group_id, user_id)
    shared_here = (
        exists()
        .where(
            WorkShare.work_id == LiteraryWork.id,
            WorkShare.target_type == "group",
            WorkShare.target_id == group_id,
        )
        .where(works.share_grants_access())
        .correlate(LiteraryWork)
    )
    return works.fetch_works(
        db,
        works.works_query(user_id)
        .where(shared_here)
        .order_by(LiteraryWork.created_at.desc(), LiteraryWork.id.desc())
        .offset(skip)
        .limit(limit),
    )
