# 連線除錯視窗

開發者用來追蹤這台裝置從 Firestore 收到的完整狀態。只在 debug build（`kDebugMode`）出現，一般玩家看不到。

## 相關檔案
- `lib/debug_connection/connection_snapshot.dart` — 把一次更新的狀態攤平成「區塊 → 欄位路徑 → 值」，並找出和上一次不同的欄位。
- `lib/debug_connection/connection_debug_overlay.dart` — 等待畫面與遊戲桌左上角的按鈕與浮動視窗。
- `lib/multiplayer/firestore_turn_based_game_controller.dart` — `connectionSnapshotStream`：組合房間控制器與遊戲狀態的串流。
- 三個遊戲控制器轉出 `connectionSnapshotStream`；三個遊戲桌（`big_two_board_widget.dart`、`poker_99_board_widget.dart`、`sevens_board_widget.dart`）放置按鈕。
- `lib/play_session/matching_screen.dart` — 等待畫面用房間控制器的串流組出快照（沒有遊戲狀態），放置按鈕。

## 行為

### 進入點
- debug build 時，等待畫面與三個遊戲桌的左上角都有一顆除錯按鈕。release / profile build 不顯示。
- 點按鈕會打開或關閉浮動視窗。視窗不擋住遊戲：視窗外的地方照樣能操作，拖曳標題列可以移動視窗。

### 視窗內容
每次收到更新就整個重畫，依序分成六區：

| 區塊 | 來源 | 內容 |
|---|---|---|
| 連線 | 房間控制器 | 我的 uid、集合名稱（`rooms`）、目前房間 id（沒有就是「無」）、我是不是房主 |
| 房間文件 | `roomStateStream` 的 `room` | 房間文件的所有欄位，`body` 除外（`body` 解開後在下一區） |
| 遊戲狀態 | `gameStateStream` | `TurnBasedGameState.toJson`，包含 `customState` 的全部欄位；單機模式也有；等待畫面沒有 |
| requests | `roomStateStream` 的 `requests` | 每筆請求的所有欄位，以請求 id 分組 |
| responses | `roomStateStream` 的 `responses` | 每筆回應的所有欄位，以回應 id 分組 |
| 等待中的房間 | `roomsStream` | 等待中（`state == open`）每一間房的所有欄位（`body` 除外），以房間 id 分組；只有等待畫面有，遊戲桌為空 |

- 巢狀的欄位攤平成路徑：物件用 `.` 連接，清單用 `[索引]`，例如 `customState.participants[0].cards[3]`。
- 時間（Firestore `Timestamp`）顯示為本機時間 `HH:mm:ss`；`null` 顯示 `null`。
- 區塊沒有任何欄位時顯示「（空）」。

### 變動標示
- 和上一次更新比對，只有這次**新增或值改變**的欄位底色標黃，並在值後面寫 `← 舊值`（新增的欄位寫 `← （無）`）。
- 這次**消失**的欄位仍顯示一列，以刪除線呈現舊值，也標黃。
- 下一次更新進來時重新比對：上一次標黃的欄位如果沒有再變，就恢復原色。
- 視窗打開後的第一次狀態沒有上一次可比，不標黃。

### 只讀
視窗不修改任何資料，也不寫 Firestore。
