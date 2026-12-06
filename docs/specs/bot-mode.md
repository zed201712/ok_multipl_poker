# 單機模式與線上模式

遊戲控制器有兩種玩法：線上模式把動作送到 Firestore 房間；單機模式在本機開一個只有使用者與機器人的虛擬房間，不碰 Firestore。使用者在等待畫面按「開始」時，如果房間裡只有自己，就離開房間、進遊戲桌開單機局。

## 相關檔案
- `lib/multiplayer/strategy/game_play_strategy.dart` — 兩種模式共用的介面：`startGame`、`restart`、`leaveRoom`、`sendGameAction`（回傳有沒有送出，本機模式一律 `true`）。
- `lib/multiplayer/strategy/online_multiplayer_strategy.dart` — 線上模式，轉呼叫 `FirestoreTurnBasedGameController`。
- `lib/multiplayer/strategy/bot_game_strategy.dart` — 單機模式，轉呼叫 `BotContext`。
- `lib/multiplayer/BotContext.dart` — 本機虛擬房間：保存房間與遊戲狀態、套用動作、通知機器人。
- `lib/multiplayer/firestore_big_two_controller.dart`、`firestore_poker_99_controller.dart`、`firestore_sevens_controller.dart`、`firestore_blackjack_controller.dart` — 遊戲控制器：建立機器人與 `BotContext`，決定何時切換模式。
- `lib/play_session/matching_screen.dart` — 等待畫面：只有自己時按「開始」導到不帶房號的遊戲桌。

## 行為

### 模式選擇
- 遊戲控制器建立時一律是線上模式。
- 等待畫面只有自己時按「開始」→ 等待畫面先 `leaveMatching()`（只剩自己的房主會直接刪除房間，見 [房間](room.md)），再導到那款遊戲的遊戲桌、不帶房號。
- 遊戲桌沒帶房號時呼叫 `startGame()`：目前房間的 `participants` ≤ 1（包含還沒有房間）→ 先 `leaveRoom()`（停止監聽線上房間；之後線上的房間更新不會蓋掉單機狀態），再換成單機模式並呼叫它的 `matchRoom()` 建立虛擬房間，最後 `startGame()`。
- 房裡有 2 人以上 → 留在線上模式，送 `start_game` 請求（見 [房間](room.md)「房間請求」）。
- 切換只會從線上到單機。控制器跟著遊戲畫面建立與銷毀，回主選單再進來會重新從線上模式開始。

### 兩種模式的差異

| 動作 | 線上模式 | 單機模式 |
|---|---|---|
| 進房 | 遊戲控制器 `joinRoom(roomId)`（配對在等待畫面完成，人數上限見 [房間](room.md)「遊戲種類」） | `BotGameStrategy.matchRoom()` 建立虛擬房間，回傳 `'bot_room'` |
| `startGame` | 送 `start_game` 請求 | 本機開局 |
| `restart` | 送 `game_action` `request_restart` | 重新建立虛擬房間（重新決定座位）並直接開局 |
| `sendGameAction` | 送 `game_action` 請求 | 本機套用動作 |
| `leaveRoom` | 見 [房間](room.md) | 不做事 |

遊戲畫面送出的動作名稱與 payload 兩種模式相同：大老二是 `play_cards {cards}`、`pass_turn`；接龍是 `play_card {card}`、`cover_card {card}`；21點是 `hit`、`stand`（payload 為空，所有人同時決定）；99 是 `play_cards`，payload 為 `Poker99PlayPayload`。

同樣的初始狀態與同一串動作，兩種模式在開局後與每個動作後推上 `gameStateStream` 的狀態相同（線上是每位玩家看到的狀態）；由差異測試 `test/differential/bot_vs_online_test.dart` 驗證。

### 機器人
| 遊戲 | 數量 | id / 名稱 | AI 類別 |
|---|---|---|---|
| 大老二 | 3 | `bot_1..3` / `Bot 1..3` | `BigTwoPlayCardsAI`（策略見 [大老二 AI](big-two-ai.md)） |
| 99 | 2 | `bot_1..2` / `bot_1..2` | `Poker99AI`（策略見 [Poker 99 規則](poker-99-rules.md)） |
| 接龍 | 3 | `bot_1..3` / `Bot 1..3` | `SevensAI`（策略見 [接龍 AI](sevens-ai.md)）；接龍線上不到 4 人時也由 bot 補位，由房主驅動，見 [接龍規則](sevens-rules.md#控制器接龍特有部分) |
| 21點 | 1（控制器的 `_botCount`） | `bot_1..` / `Bot 1..` | `BlackjackAI`（策略見 [21點規則](blackjack-rules.md#電腦玩家blackjackai)）；線上不補 |

avatarNumber 依序為 1..n。使用者資料取自建立控制器當下的 Firebase uid 與 [設定](settings.md) 的名稱、頭像。

### BotContext（虛擬房間）
- **建立房間**（`BotContext.dart:39-64`）：把使用者插到機器人名單中的隨機位置，組成 `Room`：房主與建立者都是使用者，`maxPlayers` = 機器人數 + 1，`randomizeSeats: false`，`body` 空。座位順序就是這個隨機插入後的順序。
- **開局**（`:76-91`）：`initializeGame` 產生狀態，設為 `playing`，先推上 `gameStateStream`，再訂閱它。訂閱時會收到剛推的開局狀態，之後串流每推一次狀態就通知機器人一次，所以開局只通知機器人一次。
- **使用者動作**（`:71-74`）：以使用者 uid 呼叫 delegate 的 `processAction`，把結果推上 `gameStateStream`。
- **機器人動作**：機器人透過 `onAction` 回呼呼叫 `updateStateAndAddStream`（`:101-104`），同樣推上 `gameStateStream`，進而再通知下一個機器人。
  - 21 點大家同時決定，機器人思考的 300 ms 內使用者可能已經決定，所以 `BlackjackAI` 只回報動作名稱，由控制器呼叫 `sendAction(name, playerId: botId)`，在 `BotContext` 當下的狀態上以機器人的身分套用；不帶 `playerId` 時是使用者。
- **狀態推導**（`:93-100`）：`currentPlayerId`、`winner` 直接取自 `customState`；`winner` 非 `null` 時為 `finished`，否則為 `playing`。
- **通知條件**（`:66-69`、控制器的 `onBotsAction`）：房間已建立且已開局時，才把目前狀態交給「輪到自己的機器人」；遊戲結束時交給所有機器人，讓它們送出 `request_restart`。
- 推上串流用的是 `FirestoreTurnBasedGameController.debugLocalAddStream`，只更新本機串流，不寫 Firestore。

## 已知問題
- 大老二判斷輪到哪個機器人用 `gameState.currentPlayerId`（`firestore_big_two_controller.dart:83`），99 用 `gameState.customState.currentPlayerId`（`firestore_poker_99_controller.dart:82`）。BotContext 會讓兩者一致，所以目前結果相同。
- `BotGameStrategy` 有一個沒有用到的型別參數 `T`（`bot_game_strategy.dart:4`）。
- `FirestorePoker99Controller._gameStateSubscription` 從未被賦值，只在 dispose 時取消（`firestore_poker_99_controller.dart:31`、`:145`）。
- 控制器建構時直接讀 `auth.currentUser!.uid`（`firestore_big_two_controller.dart:72`），依賴 App 啟動時已完成匿名登入（`main.dart:52`）。
