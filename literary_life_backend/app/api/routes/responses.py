from fastapi import APIRouter
from sqlalchemy import select

from app.api.deps import CurrentUser, Db, Skip
from app.models import Notification, Response, User
from app.schemas.common import RowId
from app.schemas.work import ResponseCreate, ResponseOut
from app.services.works import get_readable_work

router = APIRouter(prefix="/api/responses", tags=["回應"])


def _describe(response: Response, nickname: str) -> ResponseOut:
    out = ResponseOut.model_validate(response)
    out.author_nickname = nickname
    return out


@router.post("/", status_code=201)
def create_response(data: ResponseCreate, user: CurrentUser, db: Db) -> ResponseOut:
    work = get_readable_work(db, data.work_id, user.id)
    response = Response(work_id=work.id, user_id=user.id, content=data.content)
    db.add(response)
    if work.user_id != user.id:
        db.add(
            Notification(
                user_id=work.user_id,
                type="response",
                title="收到新回應",
                body=f"{user.nickname} 回應了你的「{work.title}」",
                related_work_id=work.id,
            )
        )
    db.commit()
    return _describe(response, user.nickname)


@router.get("/work/{work_id}")
def get_work_responses(
    work_id: RowId, user: CurrentUser, db: Db, skip: Skip = 0, limit: int = 200
) -> list[ResponseOut]:
    work = get_readable_work(db, work_id, user.id)
    rows = db.execute(
        select(Response, User.nickname)
        .join(User, User.id == Response.user_id)
        .where(Response.work_id == work.id)
        .order_by(Response.created_at.desc(), Response.id.desc())
        .offset(skip)
        .limit(min(max(limit, 1), 200))
    )
    return [_describe(response, nickname) for response, nickname in rows]
