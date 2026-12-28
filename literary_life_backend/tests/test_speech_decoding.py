"""以真正的解碼器確認 App 會上傳的格式都讀得到。

需要 speech extra（uv sync --extra speech）；沒有安裝時略過，CI 一律會安裝。
Whisper 模型本身不在測試範圍內，這裡只把模型換掉，解碼走的是正式路徑。
"""

import io
import math
import struct
from types import SimpleNamespace

import pytest

from app.core.config import Settings
from app.core.errors import BadRequest
from app.services.speech import Transcriber

av = pytest.importorskip("av")
faster_whisper = pytest.importorskip("faster_whisper")

SAMPLE_RATE = 48_000


def record(container_format: str, codec: str, seconds: int = 1) -> bytes:
    buffer = io.BytesIO()
    with av.open(buffer, "w", format=container_format) as container:
        stream = container.add_stream(codec, rate=SAMPLE_RATE, layout="mono")
        frame = av.AudioFrame(format="s16", layout="mono", samples=SAMPLE_RATE * seconds)
        frame.sample_rate = SAMPLE_RATE
        samples = (
            int(8000 * math.sin(2 * math.pi * 440 * index / SAMPLE_RATE))
            for index in range(SAMPLE_RATE * seconds)
        )
        payload = struct.pack(f"<{SAMPLE_RATE * seconds}h", *samples)
        frame.planes[0].update(payload.ljust(frame.planes[0].buffer_size, b"\0"))
        resampler = av.AudioResampler(
            format=stream.codec_context.format or "fltp",
            layout="mono",
            rate=SAMPLE_RATE,
            frame_size=stream.codec_context.frame_size or 960,
        )
        for piece in [*resampler.resample(frame), *resampler.resample(None)]:
            container.mux(stream.encode(piece))
        container.mux(stream.encode(None))
    return buffer.getvalue()


class DecodingModel:
    def transcribe(self, audio, **_):
        samples = faster_whisper.decode_audio(audio)
        duration = len(samples) / 16_000
        return [SimpleNamespace(text=f"{duration:.0f} 秒")], SimpleNamespace(duration=duration)


async def transcribe(audio: bytes) -> str:
    transcriber = Transcriber(Settings(), load_model=lambda _: DecodingModel())
    try:
        return await transcriber.transcribe(audio)
    finally:
        transcriber.close()


@pytest.fixture
def anyio_backend():
    return "asyncio"


@pytest.mark.anyio
@pytest.mark.parametrize(
    ("container_format", "codec"),
    [("ipod", "aac"), ("webm", "libopus")],
    ids=["ios-android-m4a", "web-webm"],
)
async def test_formats_recorded_by_the_app_can_be_decoded(container_format, codec):
    assert await transcribe(record(container_format, codec, seconds=2)) == "2 秒"


@pytest.mark.anyio
async def test_broken_files_ask_the_user_to_record_again():
    with pytest.raises(BadRequest, match="重新錄製"):
        await transcribe(b"not an audio file")
