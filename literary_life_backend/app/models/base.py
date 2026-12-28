from datetime import datetime
from typing import Annotated

from sqlalchemy import DateTime, ForeignKey, func
from sqlalchemy.orm import Mapped, mapped_column

IntPk = Annotated[int, mapped_column(primary_key=True)]
UserFk = Annotated[int, mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)]
WorkFk = Annotated[
    int, mapped_column(ForeignKey("literary_works.id", ondelete="CASCADE"), index=True)
]


class CreatedAt:
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), sort_order=100
    )


class Timestamps(CreatedAt):
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), sort_order=101
    )
