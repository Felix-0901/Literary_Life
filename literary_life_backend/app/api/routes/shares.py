from fastapi import APIRouter

from app.api.deps import CurrentUser, Db, Limit, Skip
from app.models import WorkShare
from app.schemas.common import WorkType
from app.schemas.share import ShareCreate, ShareFeedItem, ShareResponse
from app.services import shares as service

router = APIRouter(prefix="/api/shares", tags=["分享與社群動態"])


@router.post("/", response_model=ShareResponse, status_code=201)
def share_work(data: ShareCreate, user: CurrentUser, db: Db) -> WorkShare:
    return service.share_work(db, user, data)


@router.get("/feed")
def get_shared_feed(
    user: CurrentUser,
    db: Db,
    work_type: WorkType | None = None,
    skip: Skip = 0,
    limit: Limit = 50,
) -> list[ShareFeedItem]:
    return service.shared_feed(db, user.id, work_type=work_type, skip=skip, limit=limit)
