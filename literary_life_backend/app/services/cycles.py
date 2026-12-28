from datetime import timedelta

from sqlalchemy import select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.clock import today
from app.core.errors import BadRequest, NotFound
from app.models import WritingCycle


def _close_expired(db: Session, user_id: int) -> None:
    """結束日已過的週期視為完成。

    沒有排程工作會做這件事，所以每次讀寫週期前先整理一次；
    否則過期的週期會一直佔著「進行中」的位置，擋住新週期。
    """
    db.execute(
        update(WritingCycle)
        .where(
            WritingCycle.user_id == user_id,
            WritingCycle.status == "active",
            WritingCycle.end_date < today(),
        )
        .values(status="completed")
    )
    db.commit()


def start_cycle(db: Session, user_id: int, days: int) -> WritingCycle:
    _close_expired(db, user_id)
    start = today()
    cycle = WritingCycle(
        user_id=user_id, cycle_type=days, start_date=start, end_date=start + timedelta(days=days)
    )
    db.add(cycle)
    try:
        db.commit()
    except IntegrityError as error:
        raise BadRequest("你已經有一個進行中的週期") from error
    return cycle


def current_cycle(db: Session, user_id: int) -> WritingCycle:
    _close_expired(db, user_id)
    cycle = db.scalar(
        select(WritingCycle).where(WritingCycle.user_id == user_id, WritingCycle.status == "active")
    )
    if cycle is None:
        raise NotFound("目前沒有進行中的週期")
    return cycle


def list_cycles(db: Session, user_id: int) -> list[WritingCycle]:
    _close_expired(db, user_id)
    return list(
        db.scalars(
            select(WritingCycle)
            .where(WritingCycle.user_id == user_id)
            .order_by(WritingCycle.created_at.desc(), WritingCycle.id.desc())
        )
    )


def end_cycle(db: Session, user_id: int, cycle_id: int) -> WritingCycle:
    cycle = db.scalar(
        select(WritingCycle).where(WritingCycle.id == cycle_id, WritingCycle.user_id == user_id)
    )
    if cycle is None:
        raise NotFound("找不到此週期")
    if cycle.status != "active":
        raise BadRequest("此週期已結束")
    cycle.status = "completed"
    cycle.end_date = min(cycle.end_date, today())
    db.commit()
    return cycle
