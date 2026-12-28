# 發版檢查清單

## 發版前

- [ ] 更新 `literary_life_app/pubspec.yaml`（含 build number）、`lib/app/version.dart`、
      `literary_life_backend/pyproject.toml`、`app/__init__.py` 與 `CHANGELOG.md` 的版本
- [ ] 後端修改了相依套件時，執行 `uv lock`
- [ ] GitHub Actions 全部通過
- [ ] 有資料庫遷移時：備份正式資料庫，並以備份在本機試跑一次 `alembic upgrade head`

## 部署後端

- [ ] 確認環境變數，特別是 `SECRET_KEY`（見 [deployment.md](deployment.md)）
- [ ] 部署後 `GET /readyz` 回傳 `"status": "ready"`
- [ ] 日誌沒有「已改用臨時金鑰」

## Android

- [ ] 將 `android/key.properties.example` 複製為 `key.properties` 並填入簽章資料（不要提交）
- [ ] `flutter build appbundle --release --dart-define=API_BASE_URL=https://…`
- [ ] 以正式版安裝到實機，確認能登入（網路權限只有正式版會出問題）

## iOS

- [ ] 在 Xcode 確認 Bundle ID `com.literarylife.app`、Team 與簽章
- [ ] `flutter build ipa --release --dart-define=API_BASE_URL=https://…`

## 實機測試

- [ ] 從上一個版本直接升級：仍維持登入，資料正常
- [ ] 記一筆靈感、錄音轉文字、寫作並發布
- [ ] 分享給好友與群組，對方收到通知並能開啟
- [ ] 開啟飛航模式：App 能開啟，草稿不會遺失
- [ ] 夜讀模式與系統字級放大
