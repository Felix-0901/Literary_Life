"""時間一律以 UTC 儲存；「今天是幾號」則以使用者所在時區判斷。"""

from datetime import UTC, date, datetime

from app.core.config import get_settings


def utcnow() -> datetime:
    return datetime.now(UTC)


def local_date(moment: datetime) -> date:
    if moment.tzinfo is None:
        moment = moment.replace(tzinfo=UTC)
    return moment.astimezone(get_settings().timezone).date()


def today() -> date:
    return local_date(utcnow())
