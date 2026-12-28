from fastapi import APIRouter
from sqlalchemy import or_, select

from app.api.deps import CurrentUser, Db, Limit, Skip
from app.core.clock import utcnow
from app.core.errors import NotFound
from app.models import InspirationLog
from app.schemas.common import RowId
from app.schemas.inspiration import (
    InspirationCreate,
    InspirationResponse,
    InspirationUpdate,
)
from app.services.friends import escape_like
from app.services.works import ensure_own_cycle

router = APIRouter(prefix="/api/inspirations", tags=["靈感"])


def _get_own(db: Db, inspiration_id: int, user_id: int) -> InspirationLog:
    log = db.scalar(
        select(InspirationLog).where(
            InspirationLog.id == inspiration_id, InspirationLog.user_id == user_id
        )
    )
    if log is None:
        raise NotFound("找不到此筆靈感紀錄")
    return log


@router.post("/", response_model=InspirationResponse, status_code=201)
def create_inspiration(data: InspirationCreate, user: CurrentUser, db: Db) -> InspirationLog:
    ensure_own_cycle(db, data.cycle_id, user.id)
    log = InspirationLog(
        user_id=user.id,
        cycle_id=data.cycle_id,
        event_time=data.event_time or utcnow(),
        location=data.location or "",
        object_or_event=data.object_or_event or "",
        detail_text=data.detail_text or "",
        feeling=data.feeling or "",
        keywords=data.keywords or "",
    )
    db.add(log)
    db.commit()
    return log


@router.get("/", response_model=list[InspirationResponse])
def list_inspirations(
    user: CurrentUser,
    db: Db,
    cycle_id: RowId | None = None,
    location: str | None = None,
    feeling: str | None = None,
    object_or_event: str | None = None,
    keywords: str | None = None,
    keyword: str | None = None,
    skip: Skip = 0,
    limit: Limit = 20,
) -> list[InspirationLog]:
    """`keyword` 搜尋所有文字欄位；其餘參數各自比對同名欄位，可同時使用。"""
    log = InspirationLog
    query = select(log).where(log.user_id == user.id)
    if cycle_id is not None:
        query = query.where(log.cycle_id == cycle_id)

    def contains(value: str) -> dict[str, str]:
        return {"other": f"%{escape_like(value.strip())}%", "escape": "\\"}

    for column, value in (
        (log.location, location),
        (log.feeling, feeling),
        (log.object_or_event, object_or_event),
        (log.keywords, keywords),
    ):
        if value and value.strip():
            query = query.where(column.ilike(**contains(value)))
    if keyword and keyword.strip():
        query = query.where(
            or_(
                *(
                    column.ilike(**contains(keyword))
                    for column in (
                        log.object_or_event,
                        log.detail_text,
                        log.location,
                        log.feeling,
                        log.keywords,
                    )
                )
            )
        )
    return list(
        db.scalars(query.order_by(log.event_time.desc(), log.id.desc()).offset(skip).limit(limit))
    )


@router.get("/{inspiration_id}", response_model=InspirationResponse)
def get_inspiration(inspiration_id: RowId, user: CurrentUser, db: Db) -> InspirationLog:
    return _get_own(db, inspiration_id, user.id)


@router.put("/{inspiration_id}", response_model=InspirationResponse)
def update_inspiration(
    inspiration_id: RowId, data: InspirationUpdate, user: CurrentUser, db: Db
) -> InspirationLog:
    log = _get_own(db, inspiration_id, user.id)
    for field, value in data.model_dump(exclude_unset=True, exclude_none=True).items():
        setattr(log, field, value)
    db.commit()
    return log


@router.delete("/{inspiration_id}", status_code=204)
def delete_inspiration(inspiration_id: RowId, user: CurrentUser, db: Db) -> None:
    db.delete(_get_own(db, inspiration_id, user.id))
    db.commit()
