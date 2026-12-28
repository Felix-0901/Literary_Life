"""語音轉文字（本地 faster-whisper）。

轉錄是純 CPU 工作，一次只跑一個，其餘排隊；排隊過長時直接請使用者稍後再試，
避免小型主機被同時多段錄音拖垮，連帶影響其他 API。
"""

import asyncio
import io
import logging
from collections.abc import Callable
from concurrent.futures import ThreadPoolExecutor
from typing import Any

from app.core.config import Settings
from app.core.errors import BadRequest, TooManyRequests, UpstreamError

logger = logging.getLogger(__name__)

# 引導 Whisper 以繁體中文輸出；未提示時，中文語音常被轉成簡體。
INITIAL_PROMPT = "以下是使用者以臺灣華語口述的生活筆記，請以繁體中文記錄。"


def load_whisper_model(settings: Settings) -> Any:
    try:
        from faster_whisper import WhisperModel
    except ImportError as error:
        logger.warning("未安裝 faster-whisper（uv sync --extra speech）")
        raise UpstreamError("語音轉文字功能尚未啟用") from error

    options = {
        "device": "cpu",
        "compute_type": settings.WHISPER_COMPUTE_TYPE,
        "download_root": settings.WHISPER_MODEL_DIR,
    }
    try:
        # 映像檔已內含模型時直接使用，不連線到 Hugging Face 檢查更新。
        return WhisperModel(settings.WHISPER_MODEL_SIZE, local_files_only=True, **options)
    except Exception:
        logger.info("本機沒有 Whisper 模型，開始下載：%s", settings.WHISPER_MODEL_SIZE)
        return WhisperModel(settings.WHISPER_MODEL_SIZE, **options)


def _is_unreadable_audio(error: Exception) -> bool:
    """PyAV 對壞掉的檔案拋出 av.error.*；檔案沒有音軌時，faster-whisper 會得到 IndexError。"""
    return type(error).__module__.startswith("av.") or isinstance(error, IndexError)


class Transcriber:
    def __init__(
        self,
        settings: Settings,
        load_model: Callable[[Settings], Any] = load_whisper_model,
    ) -> None:
        self._settings = settings
        self._load_model = load_model
        self._model: Any = None
        self._executor = ThreadPoolExecutor(max_workers=1, thread_name_prefix="whisper")
        self._pending = 0

    async def transcribe(self, audio: bytes) -> str:
        if self._pending >= self._settings.WHISPER_MAX_PENDING:
            raise TooManyRequests("目前語音轉換排隊中，請稍後再試", retry_after=30)
        self._pending += 1
        try:
            return await asyncio.get_running_loop().run_in_executor(
                self._executor, self._transcribe, audio
            )
        finally:
            self._pending -= 1

    def _transcribe(self, audio: bytes) -> str:
        """在專用執行緒中執行；模型只在這條執行緒載入與使用，不需要額外的鎖。"""
        if self._model is None:
            try:
                self._model = self._load_model(self._settings)
            except UpstreamError:
                raise
            except Exception as error:
                logger.exception("Whisper 模型載入失敗")
                raise UpstreamError("語音轉文字暫時無法使用，請稍後再試") from error
        try:
            segments, info = self._model.transcribe(
                io.BytesIO(audio),
                language="zh",
                beam_size=5,
                vad_filter=True,
                initial_prompt=INITIAL_PROMPT,
            )
            # segments 是產生器，真正的辨識在迭代時才開始，因此可以先檢查長度。
            too_long = info.duration > self._settings.MAX_AUDIO_SECONDS
            text = "" if too_long else "".join(segment.text for segment in segments).strip()
        except Exception as error:
            if _is_unreadable_audio(error):
                logger.warning("音訊無法解碼：%s", error)
                raise BadRequest("無法讀取這段錄音，請重新錄製") from error
            # 其他錯誤是我們自己的問題（例如套件不相容），不能怪使用者的錄音。
            logger.exception("語音辨識失敗")
            raise UpstreamError("語音轉文字暫時無法使用，請稍後再試") from error
        if too_long:
            minutes = self._settings.MAX_AUDIO_SECONDS // 60
            raise BadRequest(f"錄音太長，請控制在 {minutes} 分鐘以內")
        if not text:
            raise BadRequest("沒有聽到說話的聲音，請靠近麥克風再錄一次")
        return text

    def close(self) -> None:
        self._executor.shutdown(wait=False, cancel_futures=True)
