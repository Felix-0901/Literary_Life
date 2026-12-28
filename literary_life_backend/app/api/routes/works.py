from fastapi import APIRouter
from sqlalchemy import delete, select
from sqlalchemy.dialects.postgresql import insert

from app.api.deps import CurrentUser, Db, Limit, Skip
from app.models import InspirationLog, LiteraryWork, WorkBookmark, WorkInspirationLink
from app.schemas.common import RowId, WorkType
from app.schemas.inspiration import InspirationResponse
from app.schemas.work import BookmarkState, WorkCreate, WorkResponse, WorkUpdate
from app.services import works as service

router = APIRouter(prefix="/api/works", tags=["作品"])


@router.post("/", status_code=201)
def create_work(data: WorkCreate, user: CurrentUser, db: Db) -> WorkResponse:
    return service.describe_work(db, service.create_work(db, user.id, data), user.id)


@router.get("/")
def list_works(
    user: CurrentUser,
    db: Db,
    cycle_id: RowId | None = None,
    genre: str | None = None,
    work_type: WorkType | None = None,
    is_published: bool | None = None,
    public: bool = False,
    skip: Skip = 0,
    limit: Limit = 20,
) -> list[WorkResponse]:
    query = service.works_query(user.id)
    if public:
        query = query.where(LiteraryWork.is_published)
    else:
        query = query.where(LiteraryWork.user_id == user.id)
        if cycle_id is not None:
            query = query.where(LiteraryWork.cycle_id == cycle_id)
        if is_published is not None:
            query = query.where(LiteraryWork.is_published.is_(is_published))
    if genre:
        query = query.where(LiteraryWork.genre == genre)
    if work_type is not None:
        query = query.where(LiteraryWork.work_type == work_type)
    return service.fetch_works(
        db,
        query.order_by(LiteraryWork.created_at.desc(), LiteraryWork.id.desc())
        .offset(skip)
        .limit(limit),
    )


@router.get("/bookmarks")
def list_bookmarked_works(
    user: CurrentUser, db: Db, skip: Skip = 0, limit: Limit = 20
) -> list[WorkResponse]:
    """收藏的作品。作者取消發布後會從清單消失，重新發布時再出現。"""
    return service.fetch_works(
        db,
        service.works_query(user.id)
        .join(
            WorkBookmark,
            (WorkBookmark.work_id == LiteraryWork.id) & (WorkBookmark.user_id == user.id),
        )
        .where(service.visible_to(user.id))
        .order_by(WorkBookmark.created_at.desc(), WorkBookmark.id.desc())
        .offset(skip)
        .limit(limit),
    )


@router.get("/{work_id}")
def get_work(work_id: RowId, user: CurrentUser, db: Db) -> WorkResponse:
    service.get_readable_work(db, work_id, user.id)
    return service.describe_work(db, work_id, user.id)


@router.put("/{work_id}")
def update_work(work_id: RowId, data: WorkUpdate, user: CurrentUser, db: Db) -> WorkResponse:
    service.update_work(db, service.get_own_work(db, work_id, user.id), data)
    return service.describe_work(db, work_id, user.id)


@router.delete("/{work_id}", status_code=204)
def delete_work(work_id: RowId, user: CurrentUser, db: Db) -> None:
    # 回應、分享、通知與靈感連結由外鍵的 ON DELETE CASCADE 一併移除。
    db.delete(service.get_own_work(db, work_id, user.id))
    db.commit()


@router.get("/{work_id}/inspirations", response_model=list[InspirationResponse])
def get_work_inspirations(work_id: RowId, user: CurrentUser, db: Db) -> list[InspirationLog]:
    work = service.get_readable_work(db, work_id, user.id)
    return list(
        db.scalars(
            select(InspirationLog)
            .join(WorkInspirationLink, WorkInspirationLink.inspiration_id == InspirationLog.id)
            .where(WorkInspirationLink.work_id == work.id)
            .order_by(InspirationLog.event_time.desc())
        )
    )


@router.post("/{work_id}/publish")
def publish_work(work_id: RowId, user: CurrentUser, db: Db) -> WorkResponse:
    service.publish_work(db, service.get_own_work(db, work_id, user.id))
    return service.describe_work(db, work_id, user.id)


@router.post("/{work_id}/unpublish")
def unpublish_work(work_id: RowId, user: CurrentUser, db: Db) -> WorkResponse:
    service.unpublish_work(db, service.get_own_work(db, work_id, user.id))
    return service.describe_work(db, work_id, user.id)


@router.put("/{work_id}/bookmark")
def bookmark_work(work_id: RowId, user: CurrentUser, db: Db) -> BookmarkState:
    work = service.get_readable_work(db, work_id, user.id)
    db.execute(
        insert(WorkBookmark).values(user_id=user.id, work_id=work.id).on_conflict_do_nothing()
    )
    db.commit()
    return BookmarkState(work_id=work.id, is_bookmarked=True)


@router.delete("/{work_id}/bookmark")
def remove_bookmark(work_id: RowId, user: CurrentUser, db: Db) -> BookmarkState:
    db.execute(
        delete(WorkBookmark).where(WorkBookmark.work_id == work_id, WorkBookmark.user_id == user.id)
    )
    db.commit()
    return BookmarkState(work_id=work_id, is_bookmarked=False)
