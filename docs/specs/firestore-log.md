# 連線紀錄

記錄這台裝置每一次從 Firestore 收到的內容與監聽錯誤，附時間。玩家在設定畫面按「複製紀錄」就能把紀錄貼給開發者。所有 build（debug / profile / release）都有。

## 相關檔案
- `lib/firestore_log/firestore_log.dart` — `FirestoreLog`：訂閱 `Logger.root`，只收 `firestore` logger 的紀錄，保留最近的筆數，匯出成文字；`formatLogTime` 時間格式。
- `lib/multiplayer/firestore_room_state_controller.dart` — 四條 Firestore 監聽收到快照或錯誤時寫入 `Logger('firestore')`。
- `lib/main.dart` — 建立 `FirestoreLog` 並以 Provider 提供。
- `lib/settings/settings_screen.dart` — 「複製紀錄」列（見 [settings.md](settings.md)）。

## 行為

### 記錄什麼
`FirestoreRoomStateController` 的四條監聽，每收到一次快照記一筆，在解析成 entity **之前**記錄原始資料：

| 標籤 | 監聽 | 內容 |
|---|---|---|
| `[room]` | 目前房間文件 | 文件的全部欄位；文件不存在時為 `null` |
| `[requests]` | 房間的 requests（我是房主的） | 整份結果，`{文件 id: 欄位}` |
| `[responses]` | 房間的 responses（給我的） | 整份結果，`{文件 id: 欄位}` |
| `[lobby]` | 等待中的房間 | 整份結果，`{文件 id: 欄位}` |

- 每筆的第一行：`時間 等級 [標籤] 路徑 fromCache=… pendingWrites=…`，第二行是 JSON。
- 監聽發生錯誤時記一筆 `SEVERE`：`時間 SEVERE [標籤] 路徑 error: 錯誤訊息`。
- 等級：快照為 `INFO`，錯誤為 `SEVERE`（release 的 root level 是 `INFO`，低於它的紀錄會被丟棄）。
- 欄位中的 Firestore `Timestamp` 以時間格式寫成字串。
- 自己送出的寫入不記錄。

### 時間格式
本機時間，含日期、毫秒與時區：`yyyy-MM-dd HH:mm:ss.SSS±hh:mm`，例如 `2026-12-06 14:03:21.457+08:00`。時間是收到的當下。

### 保留
- 只存在記憶體，App 重開就清空；不上傳。
- 最多保留 500 筆，超過時丟掉最舊的。

### 複製的內容
最前面是標頭，接著由舊到新列出全部紀錄：

```text
== Firestore log ==
copied: 2026-12-06 14:05:00.123+08:00
app: 0.0.1+1   platform: iOS   uid: u1
entries: 500 (oldest dropped: 37)
```

- `app` 是 `版本+build 號`，`uid` 未登入時為 `none`。
- `oldest dropped` 是因為超過上限而丟掉的筆數。
