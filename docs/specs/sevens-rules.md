# 接龍規則

接龍（排七、Sevens）的發牌、能出的牌、出牌／蓋牌、回合、結束與計分。規則由 `SevensDelegate` 在每次動作時計算新的 `SevensState`，所有客戶端看到的都是這份狀態。玩法依台灣常見的排七：♠7 先出、有牌必出、沒牌才蓋、蓋牌點數最少的贏（[排7玩法](https://hackmd.io/@hong0607/Bkw8CMToc)）。分鏡見 `explain/images/接龍/接龍-規則.png`。

## 相關檔案
- `lib/game_internals/sevens_delegate.dart` — 開局、處理 `play_card`／`cover_card`／`request_restart`、回合推進、能出的牌、計分與名次
- `lib/entities/sevens_state.dart`、`lib/entities/sevens_player.dart` — 對局狀態與玩家資料
- `lib/multiplayer/firestore_sevens_controller.dart` — 接龍的控制器：送出動作、建立電腦玩家
- `lib/game_internals/playing_card.dart` — 牌的表示，與大老二共用（見 [big-two-rules.md](big-two-rules.md#牌的表示poker-99-共用)）

## 行為

### 牌與點數
- 一副 52 張，沒有鬼牌（`PlayingCard.createDeck`）。
- 點數：A=1、2–10 照數字、J=11、Q=12、K=13。
- 桌面每個花色一列，列的順序由上到下 ♠ ♥ ♣ ♦，每列 A 在左、K 在右，7 在正中間。

### 開局（`initializeGame`）
- 座位取自 `room.seats`；`room.randomizeSeats` 為真時先洗亂。
- 一律 4 個座位：房間不到 4 人時，在座位後面補電腦玩家 `bot_1`、`bot_2`…（名稱 `Bot 1`…、頭像 1…），線上與單機都一樣。單機的房間本來就有 `bot_1`–`bot_3`（見 [bot-mode.md](bot-mode.md)），不再補。
- uid 以 `bot_` 開頭的玩家 `isBot = true`，由電腦玩家決策，策略見 [sevens-ai.md](sevens-ai.md)。
- 發牌：52 張從座位第一位開始輪流一張張發完，每人 13 張。

- 手牌依花色 ♠ ♥ ♣ ♦、同花色點數由小到大排序。
- 先手：持有 ♠7 的人，存在 `starterId`，也是第一個 `currentPlayerId`。

### 能出的牌（`playableCards`）
一張牌能出，要符合下列其中一項：
- 桌面還是空的：只有 ♠7。
- 這張是 7，且桌上還沒有它。
- 同花色那一列已經有牌，而這張的點數 = 該列最小點數 − 1，或 = 該列最大點數 + 1。

由此可知：每一列一定從 7 開始，往 A 和往 K 兩個方向各自一張張接；跳號的牌不能出。

### 出牌（`play_card`，payload `{card: 字串代碼}`）
依序檢查，任一不通過就回傳原狀態（不報錯）：
1. 遊戲尚未有贏家、且送出者是 `currentPlayerId`。
2. 這張牌在該玩家手上。
3. 這張牌能出（見上）。

通過後：從手牌移除、加進 `tableCards`；`lastPlayedCard` = 這張、`lastPlayedById` = 出牌者；該玩家 `lastActionWasCover = false`；推進回合。

### 蓋牌（`cover_card`，payload `{card: 字串代碼}`）
- 有牌必出：送出者手上只要有任何一張能出的牌，蓋牌就被拒絕（回傳原狀態）。
- 其餘檢查同出牌的 1、2。
- 通過後：從手牌移除、加進該玩家的 `coveredCards`；該玩家 `lastActionWasCover = true`；推進回合。`lastPlayedCard`、`lastPlayedById` 不變。
- 蓋掉的牌永遠不會上桌，所以同一列在它外側的牌（離 7 更遠的）之後也只能被蓋。

### 回合推進
- 下一位：從目前玩家沿 `seats` 往後找第一個手牌不是空的人（和大老二同一個方向）。
- 每個動作恰好用掉 1 張牌，所以一局一共 52 個動作。所有人手牌都空了就結束，不再推進。

### 結束與計分
- 分數（`scoreOf`）= 該玩家 `coveredCards` 的點數總和；沒蓋牌是 0 分。
- 名次（`ranking`）依序比：
  1. 分數少的在前。
  2. 蓋牌張數少的在前。
  3. 輪序上離先手近的在前：從 `starterId` 開始沿 `seats` 往後數。
- 結束時 `winner` = 名次第一的人，遊戲狀態轉為 finished（同步機制見 [turn-based-sync.md](turn-based-sync.md)）。

### 重開
- 有贏家後只接受 `request_restart`：送出者加入 `restartRequesters`；所有非電腦玩家都請求後，以同一個房間重新 `initializeGame`（重新洗牌、重新決定先手）。電腦玩家不用請求。

### SevensState 欄位
| 欄位 | 意義 |
|---|---|
| `participants` | 所有玩家（含補位的電腦玩家），順序與開局時的座位相同 |
| `seats` | 座位順序（uid） |
| `currentPlayerId` | 輪到誰；結束後不變 |
| `starterId` | 持 ♠7 的先手，平手時用 |
| `tableCards` | 桌上的牌（字串代碼），依出牌順序 |
| `lastPlayedCard` | 最後上桌的那張；開局為空字串 |
| `lastPlayedById` | 最後出牌的玩家；蓋牌不改變它 |
| `winner` | 贏家 uid，`null` = 進行中 |
| `restartRequesters` | 已請求重開的 uid |

### SevensPlayer 欄位
| 欄位 | 意義 |
|---|---|
| `uid`、`name`、`avatarNumber` | 身分、顯示名稱、頭像索引（見 [settings.md](settings.md)） |
| `isBot` | 是否為電腦玩家（uid 以 `bot_` 開頭） |
| `cards` | 手牌字串代碼 |
| `coveredCards` | 自己蓋掉的牌；畫面上只有自己看得到內容，結算時全部翻開 |
| `lastActionWasCover` | 這位玩家最近一個動作是蓋牌；畫面用來在座位上顯示「蓋牌」 |

### 控制器（接龍特有部分）
- 線上配對最多 4 人；房間存在共用的 `rooms` 集合，`gameType` 為 `sevens`；回合同步、配對、離開見 [turn-based-sync.md](turn-based-sync.md)、[room.md](room.md)。
- `playCard(card)` 送 `play_card`；`coverCard(card)` 送 `cover_card`；`restart()` 送重開請求。
- 電腦玩家由誰驅動：
  - 單機：和大老二一樣，建立 3 個 `SevensAI`（`bot_1`–`bot_3`）透過 `BotContext` 驅動，見 [bot-mode.md](bot-mode.md)。
  - 線上：只有房主那台驅動。房主收到新狀態、遊戲進行中且輪到 `isBot` 的玩家時，等 300 ms 由 `SevensAI` 決定動作，再用 `applyActionAs(botId, …)` 代替那個 bot 套用並寫回（見 [turn-based-sync.md](turn-based-sync.md#對外介面)）。房主交接後由新房主接手。
- `startGame()`：房間人數 ≤ 1 時離開線上房間、改用單機模式，見 [bot-mode.md](bot-mode.md)。
