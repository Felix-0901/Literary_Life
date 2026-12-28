from typing import Annotated

from fastapi import APIRouter, Depends, File, Request, UploadFile
from sqlalchemy import select

from app.api.deps import Assistant, DetachedUserId, Speech, limit_ai_usage
from app.core.config import get_settings
from app.core.database import SessionLocal
from app.core.errors import BadRequest, NotFound, PayloadTooLarge, UnsupportedMedia
from app.models import InspirationLog
from app.schemas.ai import (
    AnalysisResponse,
    AnalyzeRequest,
    DraftResponse,
    GenerateDraftRequest,
    InspirationContext,
    TranscriptResponse,
    WritingHelpRequest,
    WritingHelpResponse,
)

router = APIRouter(prefix="/api/ai", tags=["AI 輔助"], dependencies=[Depends(limit_ai_usage)])

MAX_ANALYZED_INSPIRATIONS = 50
AUDIO_SUFFIXES = (".m4a", ".mp4", ".aac", ".webm", ".ogg", ".opus", ".wav", ".mp3", ".flac")


def _cycle_inspirations(data: AnalyzeRequest, user_id: DetachedUserId) -> list[InspirationContext]:
    """在執行緒中讀完並歸還連線，之後等待 AI 時不佔用資料庫。"""
    with SessionLocal() as db:
        logs = db.scalars(
            select(InspirationLog)
            .where(InspirationLog.user_id == user_id, InspirationLog.cycle_id == data.cycle_id)
            .order_by(InspirationLog.event_time.desc())
            .limit(MAX_ANALYZED_INSPIRATIONS)
        ).all()
    if not logs:
        raise NotFound("此週期沒有靈感紀錄")
    timezone = get_settings().timezone
    return [
        InspirationContext(
            event_time=log.event_time.astimezone(timezone).strftime("%Y-%m-%d %H:%M"),
            location=log.location,
            object_or_event=log.object_or_event,
            detail_text=log.detail_text[:1000],
            feeling=log.feeling,
            keywords=log.keywords,
        )
        for log in reversed(logs)
    ]


@router.post("/analyze")
async def analyze_cycle_inspirations(
    inspirations: Annotated[list[InspirationContext], Depends(_cycle_inspirations)],
    assistant: Assistant,
) -> AnalysisResponse:
    return await assistant.analyze(inspirations)


@router.post("/help")
async def writing_assistance(data: WritingHelpRequest, assistant: Assistant) -> WritingHelpResponse:
    return await assistant.help(
        data.help_type, data.context, work_type=data.work_type, genre=data.genre
    )


@router.post("/generate-draft")
async def generate_draft(data: GenerateDraftRequest, assistant: Assistant) -> DraftResponse:
    if not data.inspirations:
        raise BadRequest("請至少提供一筆靈感")
    return await assistant.draft(data.inspirations, work_type=data.work_type, genre=data.genre)


def _is_audio(upload: UploadFile) -> bool:
    content_type = (upload.content_type or "").lower()
    # 2.x App 上傳時沒有標示格式（application/octet-stream），改看副檔名。
    # 瀏覽器會把只有聲音的 webm 標成 video/webm。
    return content_type.startswith(("audio/", "video/webm", "video/mp4")) or (
        upload.filename or ""
    ).lower().endswith(AUDIO_SUFFIXES)


@router.post("/transcribe-inspiration")
async def transcribe_inspiration(
    request: Request,
    audio: Annotated[UploadFile, File()],
    speech: Speech,
    assistant: Assistant,
) -> TranscriptResponse:
    settings = get_settings()
    if not _is_audio(audio):
        raise UnsupportedMedia("只支援錄音檔")
    limit = settings.max_audio_upload_bytes
    if (audio.size or 0) > limit:
        raise PayloadTooLarge(f"錄音檔不可超過 {settings.MAX_AUDIO_UPLOAD_MB} MB")
    content = await audio.read(limit + 1)
    if not content:
        raise BadRequest("未收到音訊內容")
    transcript = await speech.transcribe(content)
    return TranscriptResponse(
        title=await assistant.title_for_transcript(transcript), transcript=transcript
    )
