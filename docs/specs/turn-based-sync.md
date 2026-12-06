# 回合制同步

線上對局時，整局遊戲狀態以 JSON 字串存在房間文件的 `body` 欄位；只有房主會改寫它，其他玩家送請求給房主，再從房間更新讀回新狀態。遊戲規則由各遊戲的 delegate 決定：[大老二規則](big-two-rules.md)、[Poker 99 規則](poker-99-rules.md)。

## 相關檔案
- `lib/multiplayer/firestore_turn_based_game_controller.dart` — 通用的回合制控制器：解析 `body`、房主處理遊戲請求、寫回狀態、對外提供 `gameStateStream`。
- `lib/multiplayer/turn_based_game_delegate.dart` — 遊戲規則介面，由各遊戲實作。
- `lib/multiplayer/turn_based_game_state.dart` — `body` 的資料結構與 JSON 轉換；`TurnBasedCustomState` 介面。
- `lib/multiplayer/game_status.dart` — `GameStatus` 列舉與依名稱解析。
- `lib/multiplayer/firestore_room_state_controller.dart` — 底層的房間與請求，見 [房間](room.md)。

## 行為

### body 格式
`body` 是 `jsonEncode(TurnBasedGameState.toJson(delegate))`（`turn_based_game_state.dart:61-68`）：

```json
{
  "gameStatus": "playing | finished | idle",
  "currentPlayerId": "uid 或 null",
  "winner": "字串或 null",
  "customState": { ...由 delegate.stateToJson 產生... }
}
```
- 解析時 `gameStatus` 不是字串或名稱不認得 → `idle`（`turn_based_game_state.dart:47-51`、`game_status.dart:15-22`）。
- `customState` 必須實作 `TurnBasedCustomState`（提供 `currentPlayerId`、`winner`）。

### Delegate 介面
`TurnBasedGameDelegate<T>`（`turn_based_game_delegate.dart`）：

| 方法 | 用途 |
|---|---|
| `initializeGame(Room room)` | 依房間參與者產生初始 `customState` |
| `processAction(room, state, action, playerId, payload)` | 套用一個玩家動作，回傳新狀態；不合法的動作由 delegate 自己決定怎麼處理 |
| `getCurrentPlayer(state)` / `getWinner(state)` | 讓控制器讀出輪到誰、誰贏 |
| `stateFromJson` / `stateToJson` | `customState` 的序列化 |

### 狀態轉換
```
(body 空，房間 state = playing) ──房主──> playing ──getWinner 非 null──> finished
                                             ^                                  │
                                             └─── game_action 後 getWinner 為 null ┘
```
- 等待中（房間 `state == 'open'`）`body` 一律為空；何時開打由房間決定（人滿或 `start_game`），見 [房間](room.md)「房間請求」。
- `GameStatus.matching` 仍在列舉裡，但線上不會再寫入。
- `idle` 只會出現在解析失敗的 fallback 或 `TurnBasedGameState` 預設值，房主不會主動寫入。

### 房間更新時（`_onRoomStateChanged`，`firestore_turn_based_game_controller.dart`）
遊戲桌帶著房號進來時呼叫 `setRoomId(roomId)`，之後每次房間更新：
1. 沒有房間 → `gameStateStream` 推 `null`。
2. `body` 有內容 → 解析後推到 `gameStateStream`；解析失敗 → 顯示錯誤（見 [錯誤訊息](error-messages.md)）並推 `null`。
3. `body` 為空：
   - 房主且房間 `state == 'playing'` → 開局（見下方「開局」），本次結束。
   - 其他 → 推 `null`。
4. 以下只有房主執行：處理 `RoomState.requests` 裡的 `game_action`。

### 遊戲請求
非房主透過 `sendRequest` 寫請求文件；房主自己送的請求走本地處理，不寫 Firestore（見 [房間](room.md) 的「房間請求」）。

| 呼叫 | 送出的 `body` | 誰處理 |
|---|---|---|
| `startGame()` | `{action: 'start_game'}` | 房間控制器的房主：房間還是 `open` 就改成 `playing`，見 [房間](room.md) |
| `sendGameAction(name, payload)` | `{action: 'game_action', name, payload}` | 這裡的房主：有目前狀態時交給 delegate |

- **開局**（`_handleStartGame`）：`initializeGame`，寫入 `gameStatus: playing`、`currentPlayerId`、`winner: null`。
- **遊戲動作**（`_handleGameAction`）：`processAction` → 依 `getWinner` 決定 `finished` 或 `playing` → 一次寫入 `body` 與 `maxPlayers = participants.length`。
- 只刪除處理完的非本地 `game_action` 請求；其他請求留給房間控制器。
- 每筆 `game_action` 請求只套用一次（以 `requestId` 判斷，本地請求也一樣）：請求刪除生效前又收到房間更新（例如房主剛寫回 `body`）時，同一筆請求不會再套用。
- 重新開局走 `game_action`，名稱是 `request_restart`（`online_multiplayer_strategy.dart:27`），何時真正重開由 delegate 決定。

### 對外介面
- `gameStateStream`：`BehaviorSubject`，初始值 `null`。遊戲畫面用它決定顯示載入中還是牌桌。
  - 推出的狀態帶 `roomMemberIds`：房間目前 `participants` 的 uid，不寫進 `body`；房間成員變動時（例如有人離開）即使 `body` 沒變也會再推一次。[結算面板](result-panel.md)用它判斷誰已離開。單機模式為 `null`。
- `setRoomId(roomId)`：進入一間房（遊戲桌帶房號進來時）。
- `leaveRoom()`：轉呼叫房間控制器，失敗時顯示錯誤。行為見 [房間](room.md)。
- `startGame()` / `sendGameAction()`：不在房間裡或送出失敗時顯示錯誤，不往外丟；`sendGameAction()` 回傳有沒有送出（`bool`）。
- `isCurrentUserManager()`、`getCustomGameState()`。
- `applyActionAs(playerId, name, payload)`：只有房主能用，以 `playerId` 的身分套用一個遊戲動作並寫回，處理方式與「遊戲動作」相同；不是房主或沒有目前狀態時不做事。接龍的房主用它替電腦玩家出牌。
- `updateCustomGameState(state)`：直接以目前狀態加上新的 `customState` 寫回 `body`（測試模式的除錯面板使用），不檢查房主身分。
- `debugLocalAddStream(state)`：只推到本機 `gameStateStream`，不寫 Firestore；[單機模式](bot-mode.md) 用它驅動畫面。

## 已知問題
- `TurnBasedGameState.copyWith` 以 `winner ?? this.winner` 合併（`turn_based_game_state.dart:38`），無法把 `winner` 清成 `null`。重開局後 `gameStatus` 會回到 `playing`，但頂層 `winner` 仍是上一局的值（`firestore_turn_based_game_controller.dart:172-176`）。
- `_handleGameAction` 沒有捕捉 `processAction` 或 `payload` 型別轉換的例外（`:158-167`），例外會在串流監聽裡拋出，而請求不會被刪除。
