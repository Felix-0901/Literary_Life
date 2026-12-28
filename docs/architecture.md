# 架構與設計取捨

## 資料模型

```mermaid
erDiagram
  users ||--o{ auth_sessions : "登入的裝置"
  users ||--o{ writing_cycles : ""
  users ||--o{ inspiration_logs : ""
  users ||--o{ literary_works : ""
  writing_cycles |o--o{ inspiration_logs : "記錄於"
  writing_cycles |o--o{ literary_works : "成果"
  literary_works ||--o{ work_inspiration_links : ""
  inspiration_logs ||--o{ work_inspiration_links : ""
  literary_works ||--o{ work_shares : ""
  literary_works ||--o{ responses : ""
  literary_works ||--o{ work_bookmarks : ""
  users ||--o{ friends : ""
  groups ||--o{ group_members : ""
  users ||--o{ group_members : ""
  users ||--o{ notifications : ""
  quotes ||--o{ quote_favorites : ""
```

不變條件由資料庫保證，而不是只在程式裡檢查，因此同時送達的請求也不會產生矛盾的資料：

| 規則 | 做法 |
| --- | --- |
| 一個人同時只有一個進行中的週期 | `status = 'active'` 的部分唯一索引 |
| 兩個人之間只有一段好友關係，不分誰邀請誰 | `(least, greatest)` 的唯一索引 |
| 同一群組不會重複加入 | `(group_id, user_id)` 唯一 |
| 刪除作品或帳號時不留下孤兒資料 | 外鍵的 `ON DELETE` |

## 誰能讀一篇作品

規則集中在 `services/works.py` 的 `visible_to`，是一段 SQL 條件，單篇、清單、回應與靈感都使用同一份：

1. 作者本人；
2. 已發布的作品，所有登入的使用者；
3. 作者直接分享的好友，或作者分享到的群組的成員。

讀者可以轉分享已發布的作品，但轉分享不是授權：作者取消發布後，轉分享的對象就讀不到了。
為了分辨兩者，`work_shares.shared_by_id` 記錄分享者。3.0 之前的好友與群組分享沒有這項紀錄，維持原本可讀的行為。

作品連結的靈感會跟著作品一起公開，挑選靈感時畫面上會說明。

## 登入

```mermaid
sequenceDiagram
  participant A as App
  participant B as 後端
  A->>B: 登入（issue_refresh_token: true）
  B-->>A: access token（30 分鐘）+ refresh token（60 天）
  A->>B: 一般請求
  B-->>A: 401（已過期）
  A->>B: 換發（refresh token 1）
  B-->>A: 新的 access token + refresh token 2
  A->>B: 重送原本的請求
```

- Refresh token 每次換發都會更新，資料庫只存 SHA-256。舊的 token 在 60 秒後再次出現時，視為外流並撤銷這次登入；
  60 秒內則視為行動網路上的重試。
- Access token 帶有工作階段編號，每次請求都會確認沒有被撤銷，因此登出、改密碼與「登出所有裝置」立即生效。
  代價是每次請求多一個索引查詢；驗證身分本來就要讀使用者，兩者合併成同一個查詢。
- 2.x App 不會換發，後端依請求中有沒有 `issue_refresh_token` 判斷，仍發給它 24 小時的 token。
- 密碼使用 Argon2id。2.x 的 bcrypt 雜湊在下次登入成功時自動換新。

## 等待外部服務

AI 可能要等數十秒。這些端點在驗證身分後立刻歸還資料庫連線（`DetachedUserId`），否則十幾個人同時使用就會耗盡連線池，
其他 API 也跟著停擺。

語音轉錄是純 CPU 工作，在專用的單一執行緒依序處理，最多排隊 4 件，超過時請使用者稍後再試。
錄音限制 5 分鐘、15 MB，處理完就丟棄，不會保存。逐字稿轉好後才請 AI 擬標題；擬標題失敗時改用開頭幾個字，
不會丟掉已經轉好的文字。

AI 的輸入以標籤包住並移除其中的結束標籤，降低素材內容被當成指令的機會。模型只負責產生文字，沒有任何工具或資料存取能力，
結果也一律先讓使用者預覽。潤飾結果被長度上限截斷時會回報錯誤，不讓使用者用半篇文章取代全文。

## App 的幾個決定

- **離線**：個人資料與憑證一起存放，沒有網路也能開啟並繼續寫。只有後端明確拒絕憑證時才會登出。
- **草稿**：每次停止輸入 0.6 秒後寫入本機，依帳號與作品分開。後端版本較新時不還原舊的暫存。
- **清單**：共用 `PagedController`。每次重新載入都有版本號，較慢回來的舊回應會被丟棄。
- **通知**：每分鐘查一次未讀數，App 在背景時停止。沒有使用推播，因此關閉 App 後不會收到通知。

## 刻意不做的事

| 項目 | 原因 | 何時需要改變 |
| --- | --- | --- |
| Redis | 後端是單一行程，限流與維護狀態放在記憶體就足夠 | 改成多個行程或多台主機時，限流會各自計數 |
| 非同步的 SQLAlchemy | 一般端點在執行緒中執行，程式較單純；長時間等待的端點本來就不佔用連線 | 同時連線數成長到執行緒池成為瓶頸時 |
| 背景工作佇列 | 錄音長度有限，直接等待結果對使用者最單純 | 需要處理長錄音，或反向代理的逾時短於轉錄時間 |
| 動態的預先計算 | 目前每次查詢時以視窗函式去重 | 公開作品多到查詢時間明顯增加時 |

## 已知限制

- 沒有忘記密碼的流程，因為後端沒有寄信服務。
- 網頁版沒有各頁面的網址，無法以連結直接開啟某一篇作品。
- 社群沒有檢舉與封鎖功能，公開給大量使用者前應先補上。
