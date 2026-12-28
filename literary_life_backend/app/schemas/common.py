from typing import Annotated, Literal

from pydantic import BaseModel, BeforeValidator, ConfigDict, Field, StringConstraints

# PostgreSQL integer 主鍵的範圍；超出範圍的 id 直接回 422，而不是讓資料庫拋錯變成 500。
RowId = Annotated[int, Field(ge=1, le=2_147_483_647)]

WorkType = Literal["literary", "life"]

# PostgreSQL 的 text 不接受 NUL 字元，從剪貼簿貼上時偶爾會夾帶。
Text = Annotated[
    str,
    BeforeValidator(lambda value: value.replace("\x00", "") if isinstance(value, str) else value),
    StringConstraints(strip_whitespace=True),
]


class ApiModel(BaseModel):
    model_config = ConfigDict(from_attributes=True)


class Message(BaseModel):
    message: str
