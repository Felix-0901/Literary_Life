# 部署

正式環境以 Docker Compose 執行 PostgreSQL 與 API（例如 Coolify 的 Docker Compose 部署）；網頁版是獨立的靜態網站映像檔。

## 後端

```bash
docker compose up --build -d
curl http://localhost:8000/readyz
```

容器啟動時先執行資料庫遷移，成功後才開始接受請求。所有遷移在同一個交易內完成，中途失敗時資料庫維持原狀。

| 端點 | 用途 |
| --- | --- |
| `/healthz` | 行程是否存活；映像檔的 `HEALTHCHECK` 使用這個 |
| `/readyz` | 資料庫是否連得上、schema 是否為這個版本；不符合時回 503 |

### 環境變數

| 變數 | 說明 |
| --- | --- |
| `SECRET_KEY` | **請務必設定。** 簽署登入 token 的金鑰，至少 32 個字元。留空時後端改用臨時金鑰，每次重新啟動所有人都要重新登入 |
| `POSTGRES_PASSWORD` | 資料庫密碼，會組進連線網址，只能使用英數字、`-` 與 `_` |
| `BACKEND_CORS_ORIGINS` | 網頁版的網址，逗號分隔。只有 App 時不需要 |
| `AI_API_URL`、`AI_API_KEY`、`AI_MODEL` | 任何 OpenAI 相容的 Chat Completions 服務。網址包含 `/v1`，預設為 OpenAI |
| `ENVIRONMENT` | 預設 `production`：關閉 `/docs`，並且不接受來自 localhost 的網頁 |
| `ACCESS_TOKEN_EXPIRE_MINUTES` | 2.x App 使用的 token 效期，預設 1440 |
| `AI_REQUESTS_PER_HOUR` | 每人每小時可使用 AI 的次數，預設 60 |
| `LOG_LEVEL` | 預設 `INFO` |
| `WHISPER_PRELOAD`、`WHISPER_MODEL_SIZE` | 建置參數。設為 `0` 時不把語音模型放進映像檔 |

其餘選項見 [`literary_life_backend/.env.example`](../literary_life_backend/.env.example)；要使用時須自行加入 `docker-compose.yml` 的 `environment`。

### 反向代理

限流需要知道真正的來源 IP。映像檔預設信任內部網段的代理所附的 `X-Forwarded-For`（`FORWARDED_ALLOW_IPS`），適用於 Coolify 的 Traefik。
前面還有其他 CDN 時，請把它的 IP 範圍加入這個變數，否則同一節點後方的使用者會被視為同一個來源。

錄音轉文字的請求可能需要數分鐘，代理的讀取逾時應設為 180 秒以上。

## 網頁版

```bash
docker build -f literary_life_app/Dockerfile.web \
  --build-arg API_BASE_URL=https://api.example.com \
  --build-arg PUBLIC_URL=https://app.example.com \
  -t literary-life-web literary_life_app
```

- `API_BASE_URL`：瀏覽器連線的後端網址，建置時寫入。
- `PUBLIC_URL`：選填，網站自己的網址，讓連結預覽能顯示圖示。

容器使用 80 埠，`/healthz` 可作為健康檢查。錄音需要 HTTPS。

## 維護與公告

目前沒有管理介面，直接操作資料庫：

```sql
INSERT INTO maintenance_configs (is_active, message) VALUES (true, '今晚 23:00 前暫停服務');
UPDATE maintenance_configs SET is_active = false;

INSERT INTO announcements (title, content, ends_at) VALUES ('3.0 上線', '內容', now() + interval '7 days');
```

維護狀態約 2 秒後生效。期間 API 回 503，App 顯示維護畫面，結束後自動恢復。

## 備份與還原

```bash
docker compose exec -T db pg_dump -U literary_life -Fc literary_life > backup.dump
docker compose exec -T db pg_restore -U literary_life -d literary_life --clean --if-exists < backup.dump
```

## 升級注意事項

### 2.x → 3.0

不需要新增任何環境變數，直接以 `docker-compose.yml` 重新部署即可；已安裝的 2.x App 可以繼續使用，現有的登入也維持有效。

**升級前**

1. 備份資料庫。
2. 確認 `SECRET_KEY` 有值，而且不是範例檔裡的字串。2.x 在沒有設定時會以空字串簽 token，任何人都能偽造登入；
   3.0 會改用臨時金鑰，服務仍能啟動，但每次部署後所有人都要重新登入。

**行為改變**

| 項目 | 2.x | 3.0 |
| --- | --- | --- |
| 執行環境 | Compose 沒有傳入 `ENVIRONMENT`，一直以 development 執行 | 預設 `production`：`/docs` 關閉，localhost 的網頁無法連線。需要時設定 `ENVIRONMENT=development` |
| `AI_API_URL` 預設值 | 特定的第三方服務 | `https://api.openai.com/v1`。Compose 部署原本就必須自行設定，不受影響 |
| `BACKEND_CORS_ORIGINS` 預設值 | 包含特定網域 | 只有 localhost。Compose 部署原本就必須自行設定，不受影響 |
| 映像檔使用者 | root | uid 10001。若有把目錄掛載到 `/app/models`，需調整擁有者 |

**不使用 Compose、直接以後端 Dockerfile 部署時**，2.x 會使用程式內的預設值，請先明確設定 `AI_API_URL` 與 `BACKEND_CORS_ORIGINS`。

**資料庫遷移**

- 新增登入工作階段、收藏等資料表，以及唯一性限制與索引。
- 完全重複的群組成員與好友關係會合併成一筆；同一人若有多個進行中的週期，只保留最新的，其餘標記為完成。
- 內建句子中出處錯誤的 15 句換成有明確出處的句子。只處理與 2.x 內建內容完全相同的列，自行新增或修改過的不受影響。

**退回 2.x**

先執行 `alembic downgrade 20260422_0006` 再部署舊版。升級後登入過的帳號，密碼已改用 Argon2id 儲存，2.x 無法驗證；
這些使用者需要還原備份才能登入。
