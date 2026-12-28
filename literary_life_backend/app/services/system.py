from sqlalchemy import ColumnElement, or_, select
from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.models import Announcement, MaintenanceConfig


def _in_effect(model: type[Announcement] | type[MaintenanceConfig]) -> list[ColumnElement[bool]]:
    now = utcnow()
    return [
        model.is_active.is_(True),
        or_(model.starts_at.is_(None), model.starts_at <= now),
        or_(model.ends_at.is_(None), model.ends_at >= now),
    ]


def active_announcement(db: Session) -> Announcement | None:
    return db.scalar(
        select(Announcement)
        .where(*_in_effect(Announcement))
        .order_by(Announcement.updated_at.desc(), Announcement.id.desc())
        .limit(1)
    )


def active_maintenance(db: Session) -> MaintenanceConfig | None:
    return db.scalar(
        select(MaintenanceConfig)
        .where(*_in_effect(MaintenanceConfig))
        .order_by(MaintenanceConfig.updated_at.desc(), MaintenanceConfig.id.desc())
        .limit(1)
    )
