# 連線紀錄

記錄這台裝置每一次從 Firestore 收到的內容、自己送出的請求與監聽錯誤，附時間。玩家在設定畫面按「複製紀錄」就能把紀錄貼給開發者。所有 build（debug / profile / release）都有。

## 相關檔案
- `lib/firestore_log/firestore_log.dart` — `FirestoreLog`：訂閱 `Logger.root`，只收 `firestore` logger 的紀錄，保留最近的筆數，匯出時把快照轉成差異文字；`formatLogTime`、`formatLogClock` 時間格式。
- `lib/multiplayer/firestore_room_state_controller.dart` — 四條 Firestore 監聽收到快照或錯誤時、`sendRequest` 送出請求時、`startMatching` 時寫入 `Logger('firestore')`。
- `lib/multiplayer/strategy/online_multiplayer_strategy.dart` — `restart` 時記場次開始。
- `lib/main.dart` — 建立 `FirestoreLog` 並以 Provider 提供。
- `lib/settings/settings_screen.dart` — 「複製紀錄」列（見 [settings.md](settings.md)）。

## 行為

### 記錄什麼
`FirestoreRoomStateController` 的四條監聽，每收到一次快照記一筆，在解析成 entity **之前**記錄；紀錄裡存完整的原始資料（`LogRecord.object`），匯出時才轉成文字：

| 標籤 | 來源 | 內容 |
|---|---|---|
| `[room]` | 目前房間文件 | 文件的全部欄位；文件不存在時為 `null` |
| `[requests]` | 房間的 requests（我是房主的） | 整份結果，以文件 id 分 |
| `[responses]` | 房間的 responses（給我的） | 整份結果，以文件 id 分 |
| `[lobby]` | 等待中的房間 | 整份結果，以文件 id 分 |
| `[send]` | 自己送出的請求（`sendRequest`，包含房主的本地請求） | 請求的 `body` |
| `== match ==` | 開始配對（`startMatching`） | 場次開始標記 |
| `== restart ==` | 線上對局按「重新開始」（送出 `request_restart`） | 場次開始標記 |

- 監聽發生錯誤時記一筆 `SEVERE`。
- 等級：快照與送出為 `INFO`，錯誤為 `SEVERE`（release 的 root level 是 `INFO`，低於它的紀錄會被丟棄）。
- 自己對房間文件的寫入（例如房主寫回 `body`）不另外記，會以 `[room]` 快照出現。
- `alive` 請求也照樣記；目前沒有地方送出它（`sendAlivePing` 沒有呼叫端），不會洗版。

### 時間格式
- 每行開頭：本機時間 `HH:mm:ss.SSS`，例如 `14:03:21.457`。時間是收到（或送出）的當下。
- 日期與時區只寫在標頭：`yyyy-MM-dd HH:mm:ss.SSS±hh:mm`，例如 `2026-12-06 14:03:21.457+08:00`。
- 欄位裡的 Firestore `Timestamp` 也寫成 `HH:mm:ss.SSS`。

### 保留
- 只存在記憶體，App 重開就清空；不上傳。
- 最多保留 1000 筆，超過時丟掉最舊的。
- 最多保留 2 場：每個場次開始標記（`== match ==`、`== restart ==`）開始一場。記下第 3 個標記時，丟掉第 2 新的標記之前的全部紀錄（包括第一個標記前的紀錄），丟掉的筆數算進 `oldest dropped`。

### 複製的內容
最前面是標頭，接著由舊到新列出全部紀錄：

```text
== Firestore log ==
copied: 2026-12-06 14:05:00.123+08:00
app: 0.0.1+1   platform: iOS   uid: u1
entries: 1000 (oldest dropped: 37)
first: 2026-12-06 14:01:02.004+08:00
```

- `app` 是 `版本+build 號`，`uid` 未登入時為 `none`。
- `oldest dropped` 是因為超過上限而丟掉的筆數。
- `first` 是最舊那筆的時間；沒有紀錄時不印這行。

每筆快照印一行標頭，下面縮排兩格印內容：

```text
14:03:21.457 [room] rooms/r1 (server 14:03:21.400)
  body.round: 1 → 2
  body.participants[1].cards: [C1,S5] → [C1,S5,H9]
14:03:21.520 [requests] rooms/r1/requests
  + aB3x
    participantId: u2
    body.action: game_action
    body.name: hit
    body.payload: {}
  - Zq9w
14:03:22.010 [send] rooms/r1 action=game_action name=stand payload={}
14:03:25.002 [responses] rooms/r1/responses
  （無變化）
14:03:30.000 SEVERE [requests] rooms/r1/requests error: permission-denied
14:05:00.000 == restart ==
```

- **標頭行**：`時間 [標籤] 路徑`；`[room]` 文件有 `updatedAt` 時後面加 `(server <updatedAt>)`。
- **欄位**：文件的欄位攤平成一行一個 `路徑: 值`。物件用 `.` 接、清單用 `[i]`；`body` 是字串時先當 JSON 解開，以 `body.` 為前綴攤平。清單裡全是單純的值（例如手牌、`deck`）時當成一個欄位整串比對，印成 `[C1,S5]`。空物件印 `{}`，空字串印 `""`。
- 每份文件最上層的 `updatedAt` 不列進欄位（`[room]` 的放在標頭）。
- **基準**：同一條監聽（標籤＋路徑）留下的紀錄裡，第一筆印完整內容，之後只印和前一筆的差異：
  - `[room]`：有變的欄位印 `路徑: 舊 → 新`，新增或刪掉的欄位那一邊寫 `（無）`；文件不存在印 `（不存在）`。
  - `[requests]`、`[responses]`、`[lobby]` 以文件 id 比對：新增的印 `+ id` 和它全部欄位，刪除的印 `- id`，有改的印 `~ id` 和差異。基準沒有文件時印 `（無文件）`。
  - 內容和前一筆一樣時印 `（無變化）`。
  - 超過上限丟掉舊紀錄後，留下的第一筆自動成為新的基準。
- **送出**：`時間 [send] rooms/房號 key=值 …`，依序印 `body` 的每個欄位（字串直接印，其他值印成 JSON）；本地請求最後加 `local`。
- **錯誤**：`時間 SEVERE [標籤] 路徑 error: 錯誤訊息`，一行。
- **場次開始**：`時間 == match ==` 或 `時間 == restart ==`，一行。
