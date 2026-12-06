# 21 點規則

21 點（Blackjack）的發牌、同時決定要牌／停牌、回合結算與 5 回合計分。沒有莊家，玩家之間互相比：每回合點數最高（沒爆牌）的人得 1 分，打 5 回合，總分最高的贏。點數算法依標準 21 點（[Bicycle Cards](https://bicyclecards.com/how-to-play/blackjack/)）。規則由 `BlackjackDelegate` 在每次動作時計算新的 `BlackjackState`，所有客戶端看到的都是這份狀態。

## 相關檔案
- `lib/game_internals/blackjack_delegate.dart` — 開局、處理 `hit`／`stand`／`request_restart`、點數、同時決定的結算、回合與總分、名次
- `lib/entities/blackjack_state.dart`、`lib/entities/blackjack_player.dart` — 對局狀態與玩家資料
- `lib/multiplayer/firestore_blackjack_controller.dart` — 21 點的控制器：送出動作、單機的電腦玩家
- `lib/multiplayer/blackjack_ai/blackjack_ai.dart` — `BlackjackAI`：電腦玩家的決定
- `lib/game_internals/playing_card.dart` — 牌的表示，與大老二共用（見 [big-two-rules.md](big-two-rules.md#牌的表示poker-99-共用)）

## 行為

### 用詞
- **回合**：發一次牌、打到所有人都爆牌或停牌為止。一局有 5 回合。
- **一步**：回合裡，所有還在要牌的人各做一次決定，全部決定完才一起生效。

### 牌與點數
- 每回合用一副新洗的 52 張，沒有鬼牌（`PlayingCard.createDeck`）。
- 點數（`pointsOf`）：2–9 照數字，10、J、Q、K 算 10，A 算 1 或 11。整手先把 A 都算 1，有 A 且加 10 不超過 21 時，其中一張 A 算 11。
- **軟牌**（`isSoft`）：有一張 A 算 11 的手牌，例如 A+6 是軟 17。
- **爆牌**：點數超過 21。
- 一副牌一定夠一回合用：最多 6 手牌，每手停止時點數最多 21 + 10 = 31，總和最多 186；一副牌的點數總和是 340。

### 開局（`initializeGame`）
- 座位取自 `room.seats`；`room.randomizeSeats` 為真時先洗亂。
- 房間只有 1 人時，在後面補一個電腦玩家 `bot_1`（名稱 `Bot 1`、頭像 1），也就是單機局（見 [bot-mode.md](bot-mode.md)）。2 人以上不補。
- uid 以 `bot_` 開頭的玩家 `isBot = true`，由電腦玩家決定，見「電腦玩家」。
- 所有人總分 0，開始第 1 回合（見「發牌」）。

### 發牌（每回合開始）
- 洗一副新牌，照座位順序每人一張、再一輪，每人兩張。
- 每人的 `stood`、`decision` 清空；起手剛好 21 的人直接 `stood = true`（不能再變好）。
- 所有人起手都是 21 時，回合立刻結束（見「回合結束」）。

### 決定（`hit`、`stand`，payload 為空）
依序檢查，任一不通過就回傳原狀態（不報錯）：
1. 遊戲尚未結束。
2. 送出者在這局裡、這回合還沒停（`stood == false`）。
3. 送出者這一步還沒決定（`decision` 為空）。

通過後：把送出者的 `decision` 設為 `hit` 或 `stand`。送出後不能改。別人看得到他「已決定」，看不到他決定了什麼（畫面不顯示，見 [blackjack-board.md](blackjack-board.md)）。

### 一步生效
所有 `stood == false` 的人都決定了，就在同一個動作裡一起生效：
- 決定 `stand` 的人：`stood = true`。
- 決定 `hit` 的人：照座位順序各從 `deck` 最前面抽一張。抽完爆牌或剛好 21，`stood = true`。
- 所有人的 `decision` 清空，進入下一步。
- 這時所有人都 `stood == true`，回合結束。

### 回合結束
- 沒爆牌的人裡點數最高的人，每人總分（`score`）+1；同點都加。所有人都爆牌時沒有人加分。
- 這回合的結果留在 `lastRound`：每人的牌與這回合有沒有得分，給畫面顯示。
- 第 5 回合結束 → 遊戲結束（見「結束與名次」）；否則 `round` +1，重新發牌。

### 結束與名次
- 名次（`rankOf`）：總分比自己高的人數 + 1，所以同分同名次，例如總分 3、3、1 → 名次 1、1、3。
- `winner` 寫入名次 1 的人的 uid，依座位順序用 `,` 串起來。`winner` 不是 `null` 就代表結束，遊戲狀態轉為 finished（同步機制見 [turn-based-sync.md](turn-based-sync.md)）。

### 重開
- 結束後只接受 `request_restart`：送出者加入 `restartRequesters`；所有非電腦玩家都請求後，以同一個房間重新 `initializeGame`（總分歸零、從第 1 回合開始）。電腦玩家不用請求。

### 電腦玩家（`BlackjackAI`）
- 只有單機局有，誰驅動見 [bot-mode.md](bot-mode.md)。
- 這一步還沒決定、這回合還沒停時，等 300 ms 後決定：點數 < 17 → `hit`；≥ 17 → `stand`（軟 17 也停）。期間已 `dispose`、遊戲結束、或已經決定過 → 放棄。
- 不看別人的牌和總分。

### BlackjackState 欄位
| 欄位 | 意義 |
|---|---|
| `participants` | 所有玩家（含單機補位的電腦玩家），順序與開局時的座位相同 |
| `seats` | 座位順序（uid） |
| `deck` | 這回合剩下的牌堆，要牌從最前面抽 |
| `round` | 第幾回合，1–5 |
| `lastRound` | 上一個結束的回合，每人一筆 `RoundEntry`（`uid`、那回合的 `cards`、有沒有得分 `scored`）；第 1 回合還沒結束時為空 |
| `currentPlayerId` | 大家同時決定，沒有輪到誰，一律空字串（`TurnBasedCustomState` 需要這個欄位） |
| `winner` | 見「結束與名次」；`null` = 進行中 |
| `restartRequesters` | 已請求重開的 uid |

### BlackjackPlayer 欄位
| 欄位 | 意義 |
|---|---|
| `uid`、`name`、`avatarNumber` | 身分、顯示名稱、頭像索引（見 [settings.md](settings.md)） |
| `isBot` | 是否為電腦玩家（uid 以 `bot_` 開頭） |
| `cards` | 這回合的手牌，依拿到的順序；狀態裡所有人都有，畫面只在爆牌或回合結束時公開別人的點數（見 [blackjack-board.md](blackjack-board.md#對手座位)） |
| `stood` | 這回合已停（停牌、爆牌或 21） |
| `decision` | 這一步的決定：`''`（還沒決定）、`hit`、`stand` |
| `score` | 總分 |

點數、爆牌由牌算出來，不存在狀態裡。

### 控制器（21 點特有部分）
- 線上配對最多 6 人；房間存在共用的 `rooms` 集合，`gameType` 為 `blackjack`；同步、配對、離開見 [turn-based-sync.md](turn-based-sync.md)、[room.md](room.md)。
- `hit()` 送 `hit`；`stand()` 送 `stand`；`restart()` 送重開請求。
- `startGame()`：房間人數 ≤ 1 時離開線上房間、改用單機模式，見 [bot-mode.md](bot-mode.md)。
