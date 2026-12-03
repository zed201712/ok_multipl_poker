# 錯誤訊息的顯示

本機（不經 Firestore）錯誤訊息的傳遞管道：`ErrorMessageService` 是一個字串 broadcast stream，控制器把錯誤丟進去，由訂閱者決定怎麼顯示。目前正式遊戲流程中**沒有任何 UI 訂閱控制器的錯誤**，玩家看不到這些訊息；唯一會顯示的是測試模式下的除錯文字框，以及除錯狀態編輯器的 SnackBar。

## 相關檔案
- `lib/services/error_message_service.dart` — `ErrorMessageService`：`showError(String)` 送出訊息、`errorStream` 廣播、`dispose()` 關閉。
- `lib/widgets/error_overlay_widget.dart` — `ErrorOverlayWidget`：訂閱某個 `ErrorMessageService` 並以紅色清單疊加顯示；目前無人使用。
- `lib/widgets/alert_overlay.dart` — `AlertOverlay`：全螢幕半透明遮罩 + 置中內容、點擊觸發 `onTap`；目前無人使用。
- `lib/multiplayer/firestore_turn_based_game_controller.dart` — 房間與遊戲動作失敗時發出錯誤。
- `lib/game_internals/big_two_delegate.dart`、`lib/game_internals/poker_99_delegate.dart` — 可注入 `ErrorMessageService`，用來輸出除錯資訊。
- `lib/play_session/big_two_board_widget.dart`、`lib/play_session/poker_99_board_widget.dart` — 測試模式下把 delegate 的訊息寫進除錯文字框。
- `lib/play_session/debug_text_widget.dart` — 測試模式的除錯狀態編輯器（文字框 + Get/Set）。

## 行為

### ErrorMessageService
- 每次 `showError(message)` → 把字串加入 broadcast stream；當下沒有訂閱者時訊息直接遺失，不排隊、不記錄 log。
- 不是全域單例、不經 Provider 提供；每個使用者自己 `new` 一個實例。

### 誰發出錯誤
`FirestoreTurnBasedGameController` 自帶一個公開欄位 `errorMessageService`（每個控制器一個實例，控制器 `dispose()` 時一併關閉）。大老二與 Poker 99 的 Firestore 控制器都經由它發出（房間與同步流程見 [turn-based-sync.md](turn-based-sync.md)、[room.md](room.md)）：

| 時機 | 訊息 | 之後的行為 |
|---|---|---|
| 房間 `body` 解析成遊戲狀態失敗 | `Failed to parse game state: $e` | 遊戲狀態 stream 推 `null` |
| `matchAndJoinRoom` 配對失敗 | `Failed to match room: $e` | 重新拋出例外給呼叫端 |
| `leaveRoom` 失敗 | `Failed to leave room: $e` | 吞掉例外 |
| `endRoom` 失敗 | `Failed to end room: $e` | 吞掉例外 |
| `startGame`／`sendGameAction` 時不在房間內 | `You are not currently in a room` | 不送出請求 |
| `startGame` 送出請求失敗 | `Failed to send request: $e` | 吞掉例外 |
| `sendGameAction` 送出請求失敗 | `Failed to send game action: $e` | 吞掉例外 |

- 訊息為英文硬編碼，未經 `easy_localization`。
- 沒有任何程式訂閱 `errorMessageService.errorStream`，所以上表訊息目前不會顯示給玩家。

### 測試模式的除錯訊息
只在 `SettingsController.testModeOn` 為真時啟用（目前沒有 UI 可開啟，見 [settings.md](settings.md)）：
- 對局畫面 `initState` 建立自己的 `ErrorMessageService`，注入 delegate，並訂閱：每收到一則訊息就**覆蓋**除錯文字框的內容（只保留最新一則）。
- 大老二：`BigTwoDelegate.processAction` 每次處理動作前，把目前座位索引、`lockedHandType`、`lastPlayedHand`、`passCount` 與各座位 pass 狀態組成字串送出。這是狀態快照，不是錯誤。
- 大老二對局畫面在 `top: 40` 顯示 `DebugTextWidget`：「Get」把目前 `BigTwoState` JSON 填入文字框；「Set」解析文字框 JSON 並覆寫 `lastPlayedHand`、`deckCards`、`lockedHandType`，解析失敗 → 顯示 SnackBar `Error parsing state: $e`（SnackBar 依 Flutter 預設時間自動消失）。
- Poker 99：delegate 會被注入服務，但從不呼叫 `showError`；對局畫面也沒有顯示除錯文字框。

### ErrorOverlayWidget（未使用的元件）
- 必須放在 `Stack` 內（回傳 `Positioned`，左上角、寬 300）。
- 沒有訊息 → 不佔空間；有訊息 → 頂端「Clear Errors」按鈕 + 最高 200 的可捲動清單，每則紅底白字並附 ✕ 按鈕。
- 訊息累積不會自動消失；點 ✕ 移除單則，點「Clear Errors」全部清除。

### AlertOverlay（未使用的元件）
- 必須放在 `Stack` 內（`Positioned.fill`）；黑色 40% 遮罩、`child` 置中，點擊遮罩任何位置呼叫 `onTap`，由呼叫端決定是否移除。

## 已知問題
- `firestore_turn_based_game_controller.dart:22` — 控制器的 `errorMessageService` 沒有任何訂閱者，房間／動作失敗時玩家沒有任何回饋。
- `error_overlay_widget.dart:6`、`alert_overlay.dart:3` — 兩個元件在 `lib/` 中都沒有被使用。
- `alert_overlay.dart:56-58` — 檔尾註解的範例使用不存在的參數 `onClose`（實際參數為 `onTap`）。
- `big_two_board_widget.dart:74`、`poker_99_board_widget.dart:74` — 對 `errorStream` 的訂閱沒有保存、沒有取消；畫面自建的 `_errorMessageServices`（`:54`、`:55`）也從未 `dispose()`。
- `poker_99_delegate.dart:15,73` — 存了 `ErrorMessageService` 但從未使用；`poker_99_board_widget.dart:75` 寫入的除錯文字框沒有顯示在畫面上。
- `big_two_delegate.dart:123-136` — 以 `showError` 輸出非錯誤的狀態快照，命名與用途不符。
