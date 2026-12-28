from datetime import date, datetime

from pydantic import BaseModel, Field

from app.schemas.common import ApiModel


class CycleCreate(BaseModel):
    cycle_type: int = Field(default=7, ge=1, le=365)


class CycleResponse(ApiModel):
    id: int
    user_id: int
    cycle_type: int
    start_date: date
    end_date: date
    status: str
    created_at: datetime
