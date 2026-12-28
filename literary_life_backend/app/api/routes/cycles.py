from fastapi import APIRouter

from app.api.deps import CurrentUser, Db
from app.models import WritingCycle
from app.schemas.common import RowId
from app.schemas.cycle import CycleCreate, CycleResponse
from app.services import cycles as service

router = APIRouter(prefix="/api/cycles", tags=["創作週期"])


@router.post("/", response_model=CycleResponse, status_code=201)
def create_cycle(data: CycleCreate, user: CurrentUser, db: Db) -> WritingCycle:
    return service.start_cycle(db, user.id, data.cycle_type)


@router.get("/current", response_model=CycleResponse)
def get_current_cycle(user: CurrentUser, db: Db) -> WritingCycle:
    return service.current_cycle(db, user.id)


@router.get("/", response_model=list[CycleResponse])
def list_cycles(user: CurrentUser, db: Db) -> list[WritingCycle]:
    return service.list_cycles(db, user.id)


@router.put("/{cycle_id}/end", response_model=CycleResponse)
def end_cycle(cycle_id: RowId, user: CurrentUser, db: Db) -> WritingCycle:
    return service.end_cycle(db, user.id, cycle_id)
