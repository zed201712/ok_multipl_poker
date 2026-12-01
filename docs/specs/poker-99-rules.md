# Poker 99 規則

Poker 99 是輪流出一張牌、累加總點數的遊戲：總點數不可超過 99，輪到時任何一張牌都出不了的玩家輸，其他人全部獲勝。本文件涵蓋規則判定、狀態欄位與電腦玩家的出牌策略。

## 相關檔案
- `lib/game_internals/poker_99_delegate.dart` — 規則核心：發牌、出牌合法性、計分、抽牌、勝負判定、重開。
- `lib/game_internals/poker_99_action.dart` — `Poker99Action` 列舉：出牌時選擇的功能。
- `lib/entities/poker_99_state.dart` — `Poker99State`：對局狀態與下一位玩家的計算 `nextPlayerId()`。
- `lib/entities/poker_99_play_payload.dart` — `Poker99PlayPayload`：`play_cards` 行動的參數。
- `lib/entities/poker_player.dart` — `PokerPlayer`：玩家 uid、名稱、手牌、頭像。
- `lib/multiplayer/firestore_poker_99_controller.dart` — Poker 99 的控制器：組裝通用回合控制器、電腦玩家與策略。
- `lib/multiplayer/poker_99_ai/poker_99_ai.dart` — `Poker99AI`：電腦玩家的出牌決策。

牌的字串表示（如 `S1`、`H13`）與花色定義見 [big-two-rules.md](big-two-rules.md)。

## 行為

### 發牌
- 使用 54 張牌（52 張 + 鬼牌 `S0`、`H0`），建立時已洗牌（`playing_card.dart:83-94`）。
- 座位：`room.randomizeSeats` 為真時打亂 `room.seats`，否則照原順序（`poker_99_delegate.dart:21-22`）。
- 依座位順序每人發 5 張，剩下的牌成為 `deckCards`（`poker_99_delegate.dart:25-47`）。
- 初始狀態：`currentPlayerId = seats.first`、`currentScore = 0`、`isReverse = false`（`poker_99_delegate.dart:49-56`）。

### 行動入口（`processAction`）
- 已有 `winner` 時，除了 `request_restart` 之外的行動一律忽略。
- `request_restart`：把請求者加進 `restartRequesters`（不重複）；人數 ≥ `participants.length` 時以 `initializeGame(room)` 重新發牌開局（`poker_99_delegate.dart:98-115`）。
- 其他行動只接受目前玩家（`currentPlayerId`）送出；唯一的遊戲行動是 `play_cards`。
- 任何不合法的出牌都**原樣回傳舊狀態**，不報錯（見下方「出牌」各步驟）。

### 出牌（`play_cards`）
每次只出 `payload.cards.first` 一張，依序：
1. 玩家必須持有該牌，否則忽略。
2. 牌與 `payload.action` 必須相符（見功能牌表），否則忽略。
3. 套用效果計算新分數；新分數 > 99 → 忽略；< 0 → 設為 0。
4. 若 `deckCards` 還有牌，從頂端抽一張補進手牌；牌堆空了就不抽，**不會把棄牌堆回洗**（`poker_99_delegate.dart:169-173`）。
5. 出的牌放到 `discardCards` 最前面，`lastPlayedHand = [該牌]`、`lastPlayedById = 出牌者`。
6. 計算下一位玩家（見下節），`targetPlayerId` 寫回空字串。
7. 檢查勝負（見「勝負判定」）。

### 功能牌與點數
「可出」指 `getPlayableCards` 是否視為可出（`poker_99_delegate.dart:273-295`）；分數變動用 `payload.value`，由呼叫端決定正負。

| 牌 | 允許的 action | 效果 | 可出條件 |
|---|---|---|---|
| 鬼牌（value 0） | `skip`、`reverse`、`target`、`setToZero`、`setTo99` | 依所選功能 | 永遠可出 |
| 黑桃 A | `setToZero`、`increase` | 歸零，或 +`value` | 永遠可出 |
| 其他 A | `increase` | +`value`（UI 與 AI 送 1） | 分數 + 1 ≤ 99 |
| 4 | `reverse` | 反轉 `isReverse`，分數不變 | 永遠可出 |
| 5 | `target` | 指定下一位為 `payload.targetPlayerId`，分數不變 | 永遠可出 |
| 10 | `increase`、`decrease` | 分數 + `value`（±10） | 永遠可出 |
| J | `skip` | 分數不變，照順序輪到下一位（不額外跳過任何人） | 永遠可出 |
| Q | `increase`、`decrease` | 分數 + `value`（±20） | 永遠可出 |
| K | `setTo99` | 分數設為 99 | 永遠可出 |
| 2、3、6、7、8、9 | `increase` | +`value`（應為面值） | 分數 + 面值 ≤ 99 |

合法性對照：`poker_99_delegate.dart:205-242`；效果：`poker_99_delegate.dart:138-158`。

### 下一位玩家（`Poker99State.nextPlayerId()`）
```
targetPlayerId 非空 且 在 seats 中 且 該玩家仍有手牌 ──是──> 回傳 targetPlayerId
        │否
        ▼
step = isReverse ? -1 : +1，從目前玩家的座位往 step 方向找
跳過手牌為空的玩家；繞一圈回到目前玩家就停
```
- 依據：`poker_99_state.dart:87-114`。
- 手牌為空的玩家等同出局，輪到時直接跳過；因為每次出牌都會補牌，手牌只會在牌堆抽完後才變少。

### 勝負判定（`_checkEliminationAndWinner`）
- 所有玩家手牌都空 → 全員獲勝：`winner` = 所有玩家名稱以 `, ` 連接。
- 否則看「下一位玩家」：他還有手牌但 `getPlayableCards` 為空 → 他是輸家，`winner` = 其他所有玩家名稱以 `, ` 連接。
- 依據：`poker_99_delegate.dart:244-270`。
- 只有一般牌（2、3、6–9、非黑桃 A）會不可出，所以輸家一定是手上全是這些牌且都會超過 99 的人。
- `winner` 非 null 後，通用控制器把對局設為 finished（見 [turn-based-sync.md](turn-based-sync.md)）。

### 資料結構

**`Poker99State`**（`poker_99_state.dart:11-47`）

| 欄位 | 意義 |
|---|---|
| `participants` | `PokerPlayer` 列表，順序與 `seats` 相同 |
| `seats` | 座位順序（uid） |
| `currentPlayerId` | 目前該出牌的玩家 |
| `lastPlayedHand` | 最後一次出的牌（一張） |
| `lastPlayedById` | 最後出牌者 uid |
| `lastAction` | 未使用，永遠是 `''` |
| `winner` | 獲勝者名稱字串（多人以 `, ` 連接），null 表示進行中 |
| `currentScore` | 目前總點數 0–99 |
| `restartRequesters` | 已請求重開的 uid |
| `deckCards` | 未抽的牌堆 |
| `discardCards` | 棄牌堆，最新的在最前面 |
| `isReverse` | true 表示座位逆序 |
| `targetPlayerId` | 指定的下一位；只在出牌計算中暫存，存回的狀態永遠是 `''` |
| `thinkingTimeLimit` | 預設 5，Poker 99 未使用 |

`seatedPlayersList()`、`getParticipantByID()`、`indexOfPlayerInSeats()` 是查詢輔助；`isFirstTurn`、`uselessCards` 目前沒有呼叫者。

**`PokerPlayer`**：`uid`、`name`、`cards`（牌字串）、`avatarNumber`（預設 0）。

**`Poker99PlayPayload`**：`cards`（出的牌，只看第一張）、`action`（`Poker99Action`，序列化為 `Increase`/`Decrease`/`Skip`/`Reverse`/`Target`/`SetToZero`/`SetTo99`）、`value`（加減量，預設 0）、`targetPlayerId`（`target` 時使用，預設 `''`）。

### 控制器（Poker 99 特有部分）
- Firestore collection：`poker_99_rooms`（`firestore_poker_99_controller.dart:46`）。
- 線上配對最多 6 人；只有自己一人時 `startGame` 會改用 2 個電腦玩家 `bot_1`、`bot_2`（頭像 1、2）開單機局（`firestore_poker_99_controller.dart:51-68, 114-122`）。策略切換與 BotContext 見 [bot-mode.md](bot-mode.md)。
- 輪到某 bot 或對局結束時，才把狀態交給該 bot（`firestore_poker_99_controller.dart:80-87`）。
- `playCards(payload)` 送出 `play_cards` 行動。

### 電腦玩家策略（`Poker99AI`）
- 輪到自己且對局進行中：等 300 ms 後出牌；處理中不重入（`poker_99_ai.dart:40-50, 67-73`）。
- 從可出的牌中選優先度最高的一張：鬼牌 > K > Q > J > 10 > … > A（依點數由大到小）（`poker_99_ai.dart:96-102`）。
- 行動選擇（`poker_99_ai.dart:107-155`）：

| 牌 | AI 的選擇 |
|---|---|
| 鬼牌、K | `setTo99` |
| Q / 10 | 分數 +20 / +10 不超過 99 就加，否則減 |
| 5 | `target` 上家：順序時座位 −1、逆序時 +1，跳過手牌為空者（`poker_99_ai.dart:173-198`） |
| 4 | `reverse` |
| J | `skip` |
| 黑桃 A | `setToZero` |
| 其他 | `increase` 面值 |

- 對局結束且自己尚未請求重開：100 ms 後送出 `request_restart`（`poker_99_ai.dart:52-64`）。
- 沒有可出的牌時不動作（此時對局已由勝負判定結束）。

## 已知問題
- `payload.value` 沒有驗證：只檢查 action 與牌相符，`increase`/`decrease` 直接加上呼叫端給的數值，例如出 2 卻送 `value: 50`、或 `decrease` 送正數都會被接受（`lib/game_internals/poker_99_delegate.dart:139-141`）。
- `target` 沒有檢查目標不是自己；指定自己且有手牌時會再輪到自己（`lib/game_internals/poker_99_delegate.dart:149-151`、`lib/entities/poker_99_state.dart:94-97`）。
- `winner` 存的是玩家名稱而非 uid，名稱重複時無法分辨；`getWinner` 也直接回傳這個字串（`lib/game_internals/poker_99_delegate.dart:248, 261-265`）。
- `setErrorMessageService` 設定的 `_errorMessageService` 從未被使用，不合法出牌沒有任何錯誤訊息（`lib/game_internals/poker_99_delegate.dart:15, 73-75`）。
- `otherPlayers` 用座位索引去取 `participants[offset]`，依賴 `participants` 與 `seats` 同順序（`lib/game_internals/poker_99_delegate.dart:69-70`）。
- `lastAction`、`thinkingTimeLimit`、`isFirstTurn`、`uselessCards` 未使用（`lib/entities/poker_99_state.dart:18, 27, 29-30`）。
