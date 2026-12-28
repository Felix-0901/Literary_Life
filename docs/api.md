# API

完整的請求與回應格式見執行中的 `/docs`（`ENVIRONMENT=development` 時開放）。這裡列出端點與共同約定。

除了標示「公開」的端點，都需要 `Authorization: Bearer <access_token>`。

## 共同約定

- 時間為帶時區的 ISO 8601；「今天」以 `APP_TIMEZONE`（預設 `Asia/Taipei`）判斷。
- 清單以 `skip` 與 `limit`（最大 100）分頁，直接回傳陣列。
- 每個回應都有 `X-Request-ID`，與日誌中的 `request_id` 對應。
- 錯誤格式如下。`detail` 一定是可以直接顯示的一句中文，`code` 供程式判斷：

```json
{ "detail": "標題不可超過 200 個字元", "code": "validation_error", "errors": [{ "field": "title", "type": "string_too_long" }] }
```

| 狀態碼 | 意義 |
| --- | --- |
| 400 | 請求與目前狀態衝突，例如已經有進行中的週期 |
| 401 | 憑證無效或過期；登入時為帳號或密碼錯誤 |
| 403 / 404 | 沒有權限／不存在 |
| 413 / 415 | 錄音檔太大／不是錄音檔 |
| 422 | 欄位不符合格式 |
| 429 | 超過使用頻率，`Retry-After` 為需等待的秒數 |
| 502 | AI 或語音服務失敗 |
| 503 | 維護中。App 看到 503 會切換成整頁的維護畫面，因此其他情況不使用 |

## 端點

| 資源 | 端點 |
| --- | --- |
| 帳號 | `POST /api/auth/register`、`/login`、`/refresh`（公開）；`POST /logout`、`/logout-all`；`PUT /password`；`GET`、`PUT /me`；`GET /me/stats`；`POST /me/delete` |
| 每日一句 | `GET /api/quotes/daily`、`/random?exclude=`（公開）；`GET /favorites`；`PUT`、`DELETE /{id}/favorite` |
| 靈感 | `GET`、`POST /api/inspirations/`；`GET`、`PUT`、`DELETE /{id}` |
| 週期 | `GET`、`POST /api/cycles/`；`GET /current`；`PUT /{id}/end` |
| 作品 | `GET`、`POST /api/works/`；`GET`、`PUT`、`DELETE /{id}`；`POST /{id}/publish`、`/{id}/unpublish`；`GET /{id}/inspirations`；`GET /bookmarks`；`PUT`、`DELETE /{id}/bookmark` |
| 分享 | `POST /api/shares/`；`GET /feed?work_type=` |
| 回應 | `POST /api/responses/`；`GET /work/{id}` |
| 好友 | `GET /api/friends/`、`/pending`、`/search?q=`；`POST /request`；`PUT /{id}/accept`；`DELETE /{id}` |
| 群組 | `GET`、`POST /api/groups/`；`POST /join`；`GET`、`POST /{id}/members`；`POST /{id}/leave`；`GET /{id}/works` |
| 通知 | `GET /api/notifications/`、`/unread-count`；`PUT /{id}/read`、`/read-all` |
| AI | `POST /api/ai/help`、`/generate-draft`、`/analyze`、`/transcribe-inspiration` |
| 系統 | `GET /healthz`、`/readyz`、`/api/announcements/active`、`/api/maintenance/active`（公開） |

## 使用頻率限制

| 對象 | 上限 |
| --- | --- |
| 登入（同一來源、同一帳號） | 5 分鐘 10 次 |
| 登入（同一來源） | 5 分鐘 100 次 |
| 註冊（同一來源） | 1 小時 30 次 |
| AI 與語音（每人） | 1 小時 60 次，可由 `AI_REQUESTS_PER_HOUR` 調整 |
| 搜尋使用者（每人） | 1 分鐘 60 次 |
| 加入群組（每人） | 10 分鐘 20 次 |

## 相容性約定

已安裝的 App 不會同時更新，因此：

- 只新增欄位與端點，不移除、不改變既有欄位的意義。
- 新行為需要客戶端主動要求，例如登入時的 `issue_refresh_token`。
- `POST /api/ai/analyze` 的 `analysis` 維持可以直接顯示的文字，結構化的結果放在其他欄位。

3.0 有一項例外：`GET /api/friends/search` 不再回傳 `email`。任何人知道暱稱就能取得對方信箱是隱私問題，而 2.x App 並沒有使用這個欄位。
