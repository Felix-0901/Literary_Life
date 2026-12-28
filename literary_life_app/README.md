# 拾字日常：App

Flutter 3.50（需 3.47 以上），支援 iOS、Android 與網頁。

## 執行

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://localhost:8000
```

沒有指定 `API_BASE_URL` 時，Android 模擬器連到 `http://10.0.2.2:8000`，其他平台連到 `http://localhost:8000`。

```bash
dart format lib test
flutter analyze
flutter test
flutter build web --release --no-web-resources-cdn --dart-define=API_BASE_URL=https://api.example.com
```

## 目錄

```text
lib/
  app/               根元件、導覽框架、維護畫面、公告
  core/
    api/             ApiClient：憑證、換發、逾時、錯誤
    theme/           色彩、間距、字級、日夜主題、字型載入
    widgets/         跨功能共用的元件
    loadable.dart    分頁清單的共同狀態
  data/              各資源的 API 呼叫
  models/
  features/<功能>/   頁面、元件與該功能的控制器
```

狀態管理使用 [provider](https://pub.dev/packages/provider)。只屬於某位使用者的控制器掛在以使用者編號為 key 的
`_UserScope` 底下，換人登入時整棵樹重建，不需要逐一清除快取。

## 設計系統

方向是一本排版講究的文學雜誌，而不是卡片堆疊的社群 App。

- **色彩**：紙、墨、金、印泥紅。除了輸入框的提示文字，文字與底色的對比都在 4.5:1 以上；金色分成裝飾用 `gold` 與文字用 `goldInk`。
- **字級**：標題與內文用襯線體，操作與說明用黑體；只有 400 與 600 兩種粗細。
- **間距**：以 4 為單位，畫面左右留白一律取自 `Space.gutter`，圖示與文字共用同一條邊線。
- **層次**：以細線與留白分隔，不用陰影與大圓角。深色底只出現在每日一句。
- **寬度**：內文最寬 640，清單 720；840 以上改用側邊導覽，面板改為置中的對話框。
- 觸控目標至少 44；字級放大到 1.6 倍仍能完整顯示。

元件的顏色與字級一律透過 `context.colors` 與 `context.type` 取得，不直接寫色碼。

## 字型

2.x 在執行時從 Google Fonts 下載完整的 Noto TC，第一次開啟會看到字型跳動，離線則無法載入。現在改為：

| 用途 | 手機 | 網頁 |
| --- | --- | --- |
| 襯線體（標題、內文） | App 內附子集，兩種粗細共約 5.1 MB | 同一份子集的 WOFF2，共約 2.3 MB |
| 黑體（介面） | 系統字型 | 只含介面用字的子集，共約 340 KB |

子集涵蓋 Big5 常用字 5,401 字與介面用字；其餘罕用字以系統字型或 Noto Sans TC 顯示，因此標題中的罕用字可能會是黑體。
重新產生：`uv run tool/build_fonts.py`。

## 建置發行版

簽章與上架步驟見 [docs/release-checklist.md](../docs/release-checklist.md)。版本號同時寫在 `pubspec.yaml` 與
`lib/app/version.dart`，由測試確認一致。
