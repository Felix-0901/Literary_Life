# 拾字日常

把生活拾起，寫成文字。

一個記錄靈感、寫作與分享的平台：先隨手記下看見的事物，再從這些片段長出作品，最後給朋友讀。
由 Flutter App（iOS、Android、網頁）與 FastAPI 後端組成。

[![CI](https://github.com/Felix-0901/Literary_Life/actions/workflows/ci.yml/badge.svg)](https://github.com/Felix-0901/Literary_Life/actions/workflows/ci.yml)

| 首頁 | 靈感 | 編輯器 | 夜讀 |
| :---: | :---: | :---: | :---: |
| ![首頁](docs/screenshots/home.png) | ![靈感](docs/screenshots/inspirations.png) | ![編輯器](docs/screenshots/editor.png) | ![夜讀](docs/screenshots/article-night.png) |

![寬螢幕首頁](docs/screenshots/home-wide.png)

## 功能

- **靈感**：記下事件、細節、感受、地點與時間；也可以用說的，錄音會在自己的伺服器上轉成文字。
- **寫作**：只有標題、內文與一排工具的全螢幕編輯器。草稿自動存在裝置上，斷線或登入逾時都不會遺失。
- **AI 助手**：擬標題、潤飾全文、從靈感寫初稿。結果先預覽，採用後仍可復原。
- **創作週期**：給自己 1 到 365 天，結束後由 AI 歸納這段時間的主題、關鍵字與題目。
- **分享**：發布到社群，或只分享給特定好友與群組；讀者可以回應與收藏。
- **閱讀**：日間與夜讀兩種外觀、四種字級，寬螢幕維持適合閱讀的行寬。

## 架構

```mermaid
flowchart LR
  app["Flutter App<br/>iOS・Android・網頁"] -->|HTTPS / JSON| api
  subgraph server["伺服器（Docker Compose）"]
    api["FastAPI"] --> db[("PostgreSQL 16")]
    api --> whisper["faster-whisper<br/>本地語音轉文字"]
  end
  api -->|OpenAI 相容 API| llm["語言模型服務"]
```

| 目錄 | 內容 |
| --- | --- |
| [`literary_life_app`](literary_life_app/README.md) | Flutter App |
| [`literary_life_backend`](literary_life_backend/README.md) | FastAPI、SQLAlchemy、Alembic |
| [`docs/architecture.md`](docs/architecture.md) | 資料模型、關鍵流程與設計取捨 |
| [`docs/api.md`](docs/api.md) | API 一覽、錯誤格式與相容性約定 |
| [`docs/deployment.md`](docs/deployment.md) | 部署、環境變數與**升級注意事項** |
| [`docs/release-checklist.md`](docs/release-checklist.md) | 發版檢查清單 |
| [`CHANGELOG.md`](CHANGELOG.md) | 版本紀錄 |

## 在本機執行

需要 Docker。第一次建置後端會下載約 500 MB 的語音模型；不需要語音功能時，在 `.env` 設定 `WHISPER_PRELOAD=0`。

```bash
cp .env.example .env      # 填入 POSTGRES_PASSWORD 與 SECRET_KEY
docker compose -f docker-compose.yml -f docker-compose.dev.yml up --build
```

- 網頁版：<http://localhost:3000>
- API 文件：<http://localhost:8000/docs>（只在 `ENVIRONMENT=development` 時開放）
- PostgreSQL：`localhost:5433`

AI 功能需要一組 OpenAI 相容服務的金鑰（`AI_API_KEY`）；沒有設定時會顯示「AI 功能尚未啟用」，其他功能不受影響。

要修改 App 或在模擬器上執行，請看 [App 的說明](literary_life_app/README.md)。

## 品質

- 後端測試在 PostgreSQL 上執行正式的資料庫遷移，涵蓋授權、分享範圍、token 換發、從 2.1 升級與錄音解碼。
- App 測試以假後端啟動完整的 App，並在五種尺寸與字級下逐一打開每個畫面，確認沒有內容溢出。
- GitHub Actions 另外驗證兩個 Docker 映像檔能啟動，以及 Android 正式版與 iOS（不簽章）能建置。

尚未驗證的部分：真正的 Whisper 模型與語言模型的輸出品質（測試中兩者都以替代品取代），以及 3.0 版在實機上的操作。

截圖中的內容是示範資料；AI 的回覆來自本機的替代服務，不是真正的模型輸出。

## 授權

程式碼以 [MIT](LICENSE) 授權。隨附的 Noto Serif TC 與 Noto Sans TC 字型子集採用
[SIL Open Font License 1.1](literary_life_app/assets/fonts/OFL.txt)。
