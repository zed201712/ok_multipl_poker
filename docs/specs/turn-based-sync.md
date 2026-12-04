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
  "gameStatus": "matching | playing | finished | idle",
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
(body 空) ──房主──> matching ──人數到 maxPlayers 或收到 start_game──> playing ──getWinner 非 null──> finished
                                                                        ^                                  │
                                                                        └─── game_action 後 getWinner 為 null ┘
```
`idle` 只會出現在解析失敗的 fallback 或 `TurnBasedGameState` 預設值，房主不會主動寫入。

### 房間更新時（`_onRoomStateChanged`，`firestore_turn_based_game_controller.dart:73-113`）
1. 沒有房間 → `gameStateStream` 推 `null`。
2. `body` 有內容 → 解析後推到 `gameStateStream`；解析失敗 → 顯示錯誤（見 [錯誤訊息](error-messages.md)）並推 `null`。
3. `body` 為空：
   - 房主 → 用 `initializeGame` 產生狀態，以 `matching` 寫回 `body`，本次結束（等下一次房間更新再往下走）。
   - 非房主 → 推 `null`。
4. 以下只有房主執行：
   - 狀態為 `matching`、`participants.length >= maxPlayers` 且 maxPlayers > 0 → 直接開局（不需要請求）。這裡的 maxPlayers 是本機 `matchAndJoinRoom` 傳入的值，由遊戲決定：大老二 4、Poker 99 6。
   - 否則依序處理 `RoomState.requests`。

### 遊戲請求
非房主透過 `sendRequest` 寫請求文件；房主自己送的請求走本地處理，不寫 Firestore（見 [房間](room.md) 的「房間請求」）。

| 呼叫 | 送出的 `body` | 房主處理（`:115-186`） |
|---|---|---|
| `startGame()` | `{action: 'start_game'}` | 只在 `matching` 時開局 |
| `sendGameAction(name, payload)` | `{action: 'game_action', name, payload}` | 有目前狀態時交給 delegate |

- **開局**（`_handleStartGame`，`:132-155`）：重新 `initializeGame`，寫入 `gameStatus: playing`、`currentPlayerId`、`winner: null`。若是人數到齊自動開局，順便刪掉所有尚未處理的 `start_game` 請求。
- **遊戲動作**（`_handleGameAction`，`:157-186`）：`processAction` → 依 `getWinner` 決定 `finished` 或 `playing` → 一次寫入 `body` 與 `maxPlayers = participants.length`。把 `maxPlayers` 改成目前人數，讓 `matchRoom` 不再把這個房間當成有空位。
- 處理完的非本地請求一律刪除（`:128`）。
- 重新開局走 `game_action`，名稱是 `request_restart`（`online_multiplayer_strategy.dart:27`），何時真正重開由 delegate 決定。

### 對外介面
- `gameStateStream`：`BehaviorSubject`，初始值 `null`。遊戲畫面用它決定顯示配對介面還是牌桌。
- `matchAndJoinRoom(maxPlayers, randomizeSeats = true)`：記住 maxPlayers 後呼叫房間配對；失敗時顯示錯誤並往外丟。
- `leaveRoom()` / `endRoom()`：轉呼叫房間控制器，失敗時顯示錯誤。行為見 [房間](room.md)。
- `startGame()` / `sendGameAction()`：不在房間裡或送出失敗時顯示錯誤，不往外丟。
- `isCurrentUserManager()`、`getCustomGameState()`。
- `applyActionAs(playerId, name, payload)`：只有房主能用，以 `playerId` 的身分套用一個遊戲動作並寫回，處理方式與「遊戲動作」相同；不是房主或沒有目前狀態時不做事。接龍的房主用它替電腦玩家出牌。
- `updateCustomGameState(state)`：直接以目前狀態加上新的 `customState` 寫回 `body`（測試模式的除錯面板使用），不檢查房主身分。
- `debugLocalAddStream(state)`：只推到本機 `gameStateStream`，不寫 Firestore；[單機模式](bot-mode.md) 用它驅動畫面。

## 已知問題
- `TurnBasedGameState.copyWith` 以 `winner ?? this.winner` 合併（`turn_based_game_state.dart:38`），無法把 `winner` 清成 `null`。重開局後 `gameStatus` 會回到 `playing`，但頂層 `winner` 仍是上一局的值（`firestore_turn_based_game_controller.dart:172-176`）。
- `_processRequests` 會刪除所有非本地請求，包含由房間控制器負責的 `join`、`leave`、`alive`、`end_room`（`firestore_turn_based_game_controller.dart:128`）。目前沒有出事，是因為房間控制器在同一次更新裡先同步開始處理（`firestore_room_state_controller.dart:91-92`），而 `gameStateStream` 的監聽者是非同步收到的；處理順序一改，請求就會遺失。
- 請求在刪除完成前若又收到一次房間更新（例如房主剛寫回 `body`），同一個請求會被再處理一次（`:115-129`），能不能擋下重複動作要看 delegate。
- `_handleGameAction` 沒有捕捉 `processAction` 或 `payload` 型別轉換的例外（`:158-167`），例外會在串流監聽裡拋出，而請求不會被刪除。
- `_handleStartGame` 忽略傳入的 `room` 參數，改讀串流目前的值（`:132-134`）。
- 開局時沒有更新 `maxPlayers`，要到第一個 `game_action` 才改（`:183`）。在這之前人數未滿上限的房間仍會被其他人配對加入，而新加入者不在 `customState` 裡。
- 線上 maxPlayers 寫死 6（`online_multiplayer_strategy.dart:13`），所以只有 6 人到齊才會自動開局；大老二控制器的註解寫 4 人（`firestore_big_two_controller.dart:94`）。
