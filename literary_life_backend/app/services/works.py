from collections.abc import Iterable, Sequence

from sqlalchemy import ColumnElement, Select, and_, delete, exists, func, or_, select
from sqlalchemy.orm import Session, aliased

from app.core.clock import local_date
from app.core.errors import BadRequest, Forbidden, NotFound
from app.models import (
    GroupMember,
    InspirationLog,
    LiteraryWork,
    Response,
    User,
    WorkBookmark,
    WorkInspirationLink,
    WorkShare,
    WritingCycle,
)
from app.schemas.work import WorkCreate, WorkResponse, WorkUpdate

CompletedCycle = aliased(WritingCycle)

type WorkRows = Select[LiteraryWork, str, int, bool, WritingCycle | None]


# ── 可見範圍 ──────────────────────────────────────────────────────────────────


def share_reaches(viewer_id: int) -> ColumnElement[bool]:
    """這筆分享的對象是否包含 viewer（直接分享，或分享到他所在的群組）。"""
    viewer_groups = select(GroupMember.group_id).where(GroupMember.user_id == viewer_id)
    return or_(
        and_(WorkShare.target_type == "friend", WorkShare.target_id == viewer_id),
        and_(WorkShare.target_type == "group", WorkShare.target_id.in_(viewer_groups)),
    )


def share_grants_access() -> ColumnElement[bool]:
    """分享本身是否足以開放閱讀。

    只有作者能授權別人讀未發布的作品。讀者轉分享已發布的作品時不會變成新的授權：
    作者取消發布後，那些轉分享也跟著失效。
    3.0 之前沒有記錄分享者（NULL），無法分辨，維持原本可讀的行為。
    """
    return or_(
        LiteraryWork.is_published,
        WorkShare.shared_by_id.is_(None),
        WorkShare.shared_by_id == LiteraryWork.user_id,
    )


def visible_to(viewer_id: int) -> ColumnElement[bool]:
    return or_(
        LiteraryWork.user_id == viewer_id,
        LiteraryWork.is_published,
        exists()
        .where(WorkShare.work_id == LiteraryWork.id, share_reaches(viewer_id))
        .where(share_grants_access())
        .correlate(LiteraryWork),
    )


def get_readable_work(db: Session, work_id: int, viewer_id: int) -> LiteraryWork:
    row = db.execute(
        select(LiteraryWork, visible_to(viewer_id)).where(LiteraryWork.id == work_id)
    ).one_or_none()
    if row is None:
        raise NotFound("找不到此作品")
    work, readable = row
    if not readable:
        raise Forbidden("無權閱讀此作品")
    return work


def get_own_work(db: Session, work_id: int, user_id: int) -> LiteraryWork:
    work = db.scalar(
        select(LiteraryWork).where(LiteraryWork.id == work_id, LiteraryWork.user_id == user_id)
    )
    if work is None:
        raise NotFound("找不到此作品")
    return work


# ── 查詢 ──────────────────────────────────────────────────────────────────────


def response_count() -> ColumnElement[int]:
    return (
        select(func.count(Response.id))
        .where(Response.work_id == LiteraryWork.id)
        .correlate(LiteraryWork)
        .scalar_subquery()
    )


def is_bookmarked_by(viewer_id: int) -> ColumnElement[bool]:
    return (
        exists()
        .where(WorkBookmark.work_id == LiteraryWork.id, WorkBookmark.user_id == viewer_id)
        .correlate(LiteraryWork)
    )


def works_query(viewer_id: int) -> WorkRows:
    """作品與其附屬資訊一次查完，任何清單都不會隨筆數增加查詢次數。"""
    return (
        select(
            LiteraryWork,
            User.nickname,
            response_count(),
            is_bookmarked_by(viewer_id),
            CompletedCycle,
        )
        .join(User, User.id == LiteraryWork.user_id)
        .outerjoin(CompletedCycle, CompletedCycle.id == LiteraryWork.completed_cycle_id)
    )


def _inspiration_ids(db: Session, work_ids: Sequence[int]) -> dict[int, list[int]]:
    if not work_ids:
        return {}
    rows = db.execute(
        select(WorkInspirationLink.work_id, WorkInspirationLink.inspiration_id)
        .where(WorkInspirationLink.work_id.in_(work_ids))
        .order_by(WorkInspirationLink.id)
    )
    grouped: dict[int, list[int]] = {}
    for work_id, inspiration_id in rows:
        grouped.setdefault(work_id, []).append(inspiration_id)
    return grouped


def fetch_works(db: Session, query: WorkRows) -> list[WorkResponse]:
    rows = db.execute(query).all()
    inspiration_ids = _inspiration_ids(db, [row[0].id for row in rows])
    results = []
    for work, nickname, responses, bookmarked, cycle in rows:
        item = WorkResponse.model_validate(work)
        item.author_nickname = nickname
        item.response_count = responses
        item.is_bookmarked = bookmarked
        item.inspiration_ids = inspiration_ids.get(work.id, [])
        if cycle is not None:
            item.completed_cycle_start_date = cycle.start_date
            item.completed_cycle_end_date = cycle.end_date
            item.completed_cycle_type = cycle.cycle_type
            item.completed_cycle_status = cycle.status
        results.append(item)
    return results


def describe_work(db: Session, work_id: int, viewer_id: int) -> WorkResponse:
    return fetch_works(db, works_query(viewer_id).where(LiteraryWork.id == work_id))[0]


# ── 寫入 ──────────────────────────────────────────────────────────────────────


def normalize_hashtags(value: str) -> str:
    tags = (tag if tag.startswith("#") else f"#{tag}" for tag in value.split())
    return " ".join(dict.fromkeys(tag for tag in tags if tag.strip("#")))


def _own_cycle(db: Session, cycle_id: int, user_id: int) -> WritingCycle | None:
    return db.scalar(
        select(WritingCycle).where(WritingCycle.id == cycle_id, WritingCycle.user_id == user_id)
    )


def ensure_own_cycle(db: Session, cycle_id: int | None, user_id: int) -> None:
    if cycle_id is not None and _own_cycle(db, cycle_id, user_id) is None:
        raise BadRequest("無效的創作週期")


def _completed_cycle(db: Session, cycle_id: int | None, user_id: int) -> WritingCycle | None:
    if cycle_id is None:
        return None
    cycle = _own_cycle(db, cycle_id, user_id)
    if cycle is None:
        raise BadRequest("無效的完成週期")
    if cycle.status != "completed":
        raise BadRequest("只能選擇已完成的週期")
    return cycle


def _validate_inspirations(
    db: Session, ids: Iterable[int], user_id: int, cycle: WritingCycle | None
) -> list[int]:
    unique_ids = list(dict.fromkeys(ids))
    if not unique_ids:
        return []
    inspirations = db.scalars(
        select(InspirationLog).where(
            InspirationLog.user_id == user_id, InspirationLog.id.in_(unique_ids)
        )
    ).all()
    if len(inspirations) != len(unique_ids):
        raise BadRequest("包含無效的靈感來源")
    if cycle is not None:
        for inspiration in inspirations:
            within = cycle.start_date <= local_date(inspiration.event_time) <= cycle.end_date
            if inspiration.cycle_id != cycle.id and not within:
                raise BadRequest("所選靈感需落在完成週期期間內")
    return unique_ids


def _link_inspirations(db: Session, work_id: int, inspiration_ids: Iterable[int]) -> None:
    db.add_all(
        WorkInspirationLink(work_id=work_id, inspiration_id=inspiration_id)
        for inspiration_id in inspiration_ids
    )


def create_work(db: Session, user_id: int, data: WorkCreate) -> int:
    ensure_own_cycle(db, data.cycle_id, user_id)
    cycle = _completed_cycle(db, data.completed_cycle_id, user_id)
    inspiration_ids = _validate_inspirations(db, data.inspiration_ids, user_id, cycle)
    work = LiteraryWork(
        user_id=user_id,
        cycle_id=data.cycle_id,
        completed_cycle_id=data.completed_cycle_id,
        title=data.title,
        work_type=data.work_type,
        genre=data.genre,
        content=data.content,
        # 公開與否只由 publish 決定，避免出現「標示公開卻沒有發布」的作品。
        visibility="private" if data.visibility == "public" else data.visibility,
        hashtags=normalize_hashtags(data.hashtags),
    )
    db.add(work)
    db.flush()
    _link_inspirations(db, work.id, inspiration_ids)
    db.commit()
    return work.id


def update_work(db: Session, work: LiteraryWork, data: WorkUpdate) -> None:
    provided = data.model_fields_set
    if "completed_cycle_id" in provided:
        _completed_cycle(db, data.completed_cycle_id, work.user_id)
        work.completed_cycle_id = data.completed_cycle_id

    for field in ("title", "work_type", "genre", "content"):
        if (value := getattr(data, field)) is not None:
            setattr(work, field, value)
    if data.hashtags is not None:
        work.hashtags = normalize_hashtags(data.hashtags)
    if data.visibility is not None and not work.is_published and data.visibility != "public":
        work.visibility = data.visibility

    if data.inspiration_ids is not None:
        cycle = _completed_cycle(db, work.completed_cycle_id, work.user_id)
        inspiration_ids = _validate_inspirations(db, data.inspiration_ids, work.user_id, cycle)
        db.execute(delete(WorkInspirationLink).where(WorkInspirationLink.work_id == work.id))
        _link_inspirations(db, work.id, inspiration_ids)
    db.commit()


def _remove_public_shares(db: Session, work_id: int) -> None:
    db.execute(
        delete(WorkShare).where(WorkShare.work_id == work_id, WorkShare.target_type == "public")
    )


def publish_work(db: Session, work: LiteraryWork, *, message: str = "") -> WorkShare:
    """發布作品。重新發布會換一筆新的公開分享，讓作品回到社群最上方。"""
    work.is_published = True
    work.visibility = "public"
    _remove_public_shares(db, work.id)
    share = WorkShare(
        work_id=work.id, target_type="public", shared_by_id=work.user_id, message=message
    )
    db.add(share)
    db.commit()
    return share


def unpublish_work(db: Session, work: LiteraryWork) -> None:
    work.is_published = False
    if work.visibility == "public":
        work.visibility = "private"
    _remove_public_shares(db, work.id)
    db.commit()
