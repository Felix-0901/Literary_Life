# 拾字日常：後端

FastAPI + SQLAlchemy 2.1 + PostgreSQL 16，Python 3.12 以上，以 [uv](https://docs.astral.sh/uv/) 管理相依套件。

## 目錄

```text
app/
  main.py            建立應用程式：中介層、路由、啟動與關閉
  api/
    deps.py          共用相依：目前使用者、限流、分頁參數
    routes/          每個資源一個檔案，只處理 HTTP
  services/          商業邏輯與查詢
    ai/client.py     OpenAI 相容 API 的連線、重試與錯誤轉換
    ai/assistant.py  提示詞與回覆整理
    speech.py        faster-whisper 的排隊與錯誤轉換
  models/            資料表
  schemas/           請求與回應格式，含長度與範圍檢查
  core/              設定、安全、日誌、限流、中介層
  data/quotes.json   內建的每日一句（皆標明出處）
alembic/versions/    資料庫遷移
tests/
```

## 開發

需要一個 PostgreSQL。測試會清空資料庫，因此只接受名稱以 `_test` 結尾者，並會自行建立。

```bash
docker run -d --name literary-life-db -p 5432:5432 \
  -e POSTGRES_USER=literary_life -e POSTGRES_PASSWORD=literary_life -e POSTGRES_DB=literary_life \
  postgres:16-alpine

cp .env.example .env
uv sync                                  # 需要語音功能時加上 --extra speech
uv run alembic upgrade head
uv run uvicorn app.main:app --reload     # http://localhost:8000/docs
```

檢查與測試：

```bash
uv run ruff check . && uv run ruff format --check .
uv run mypy
uv run pytest
```

資料庫不在 `localhost:5432` 時，以 `TEST_DATABASE_URL` 指定。
`tests/test_speech_decoding.py` 以真正的解碼器檢查錄音格式，沒有安裝 `speech` extra 時會略過。

## 修改資料表

1. 修改 `app/models/`。
2. `uv run alembic revision --autogenerate -m "說明"`，並逐行檢查產生的內容。
3. `uv run pytest tests/test_migrations.py` 會確認模型與遷移後的資料庫完全一致。

遷移只往前走，且不得刪除使用者資料；既有的 App 版本仍會連到新的後端。

## 環境變數

全部列在 [`.env.example`](.env.example)，部署相關說明見 [docs/deployment.md](../docs/deployment.md)。
