from typing import Annotated

from pydantic import BaseModel, Field

from app.schemas.common import RowId, Text, WorkType

Genre = Annotated[Text, Field(max_length=50)]


class AnalyzeRequest(BaseModel):
    cycle_id: RowId


class AnalysisResponse(BaseModel):
    # 2.x App 只會把 `analysis` 直接顯示出來，因此它是排版好的文字；其餘欄位供 3.x 使用。
    analysis: str
    themes: list[str] = Field(default_factory=list)
    keywords: list[str] = Field(default_factory=list)
    emotions: list[str] = Field(default_factory=list)
    recommended_genre: str = ""
    title_suggestions: list[str] = Field(default_factory=list)
    opening_suggestions: list[str] = Field(default_factory=list)


class WritingHelpRequest(BaseModel):
    help_type: Annotated[str, Field(max_length=20)]  # title, polish
    context: Annotated[str, Field(min_length=1, max_length=12_000)]
    work_type: WorkType = "literary"
    genre: Genre | None = None


class WritingHelpResponse(BaseModel):
    result: str
    suggestions: list[str] = Field(default_factory=list)


class InspirationContext(BaseModel):
    event_time: Annotated[Text, Field(max_length=40)] | None = ""
    location: Annotated[Text, Field(max_length=200)] | None = ""
    object_or_event: Annotated[Text, Field(max_length=500)] | None = ""
    detail_text: Annotated[Text, Field(max_length=10_000)] | None = ""
    feeling: Annotated[Text, Field(max_length=200)] | None = ""
    keywords: Annotated[Text, Field(max_length=500)] | None = ""


class GenerateDraftRequest(BaseModel):
    work_type: WorkType = "literary"
    genre: Genre | None = None
    inspirations: Annotated[list[InspirationContext], Field(max_length=30)] = Field(
        default_factory=list
    )


class DraftResponse(BaseModel):
    title: str
    content: str


class TranscriptResponse(BaseModel):
    title: str
    transcript: str
