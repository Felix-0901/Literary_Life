import asyncio
import logging
from dataclasses import dataclass
from typing import Any, Protocol

import httpx2 as httpx

from app.core.errors import UpstreamError

logger = logging.getLogger(__name__)

RETRYABLE_STATUS = frozenset({408, 425, 429, 500, 502, 503, 504})


@dataclass(frozen=True, slots=True)
class Completion:
    text: str
    truncated: bool


class ChatModel(Protocol):
    async def complete(
        self, *, system: str, user: str, max_tokens: int, temperature: float = 0.8
    ) -> Completion: ...


class OpenAICompatibleClient:
    """呼叫任何 OpenAI 相容的 Chat Completions 端點。

    對使用者只回報「暫時無法使用」這類訊息；上游網址、狀態碼與原始內容只進日誌。
    """

    def __init__(
        self,
        http: httpx.AsyncClient,
        *,
        base_url: str,
        api_key: str,
        model: str,
        attempts: int = 2,
        backoff_seconds: float = 0.8,
    ) -> None:
        self._http = http
        self._url = f"{base_url.rstrip('/')}/chat/completions"
        self._api_key = api_key
        self._model = model
        self._attempts = attempts
        self._backoff = backoff_seconds

    async def complete(
        self, *, system: str, user: str, max_tokens: int, temperature: float = 0.8
    ) -> Completion:
        if not self._api_key:
            raise UpstreamError("AI 功能尚未啟用")
        payload = {
            "model": self._model,
            "messages": [
                {"role": "system", "content": system},
                {"role": "user", "content": user},
            ],
            "temperature": temperature,
            "max_tokens": max_tokens,
        }
        for attempt in range(1, self._attempts + 1):
            try:
                response = await self._http.post(
                    self._url,
                    json=payload,
                    headers={"Authorization": f"Bearer {self._api_key}"},
                )
            except httpx.TimeoutException as error:
                # 逾時代表已經等很久了，再試一次只會讓使用者等兩倍時間。
                logger.warning("AI 服務逾時")
                raise UpstreamError("AI 回應逾時，請稍後再試") from error
            except httpx.HTTPError as error:
                logger.warning("AI 服務連線失敗：%s", error)
                if attempt == self._attempts:
                    raise UpstreamError("AI 暫時無法使用，請稍後再試") from error
            else:
                if response.is_success:
                    return _parse_completion(response)
                logger.warning("AI 服務回傳 %d：%s", response.status_code, response.text[:300])
                if response.status_code not in RETRYABLE_STATUS or attempt == self._attempts:
                    raise UpstreamError(
                        "AI 目前使用人數較多，請稍後再試"
                        if response.status_code == httpx.codes.TOO_MANY_REQUESTS
                        else "AI 暫時無法使用，請稍後再試"
                    )
            await asyncio.sleep(self._backoff * attempt)
        raise AssertionError("unreachable")


def _parse_completion(response: httpx.Response) -> Completion:
    try:
        data: dict[str, Any] = response.json()
        choice = data["choices"][0]
        text = choice["message"]["content"]
    except (ValueError, KeyError, IndexError, TypeError) as error:
        logger.warning("AI 回傳格式無法解析：%s", response.text[:300])
        raise UpstreamError("AI 回傳的內容無法使用，請再試一次") from error
    if not isinstance(text, str) or not text.strip():
        raise UpstreamError("AI 沒有產生內容，請再試一次")
    return Completion(text=text.strip(), truncated=choice.get("finish_reason") == "length")
