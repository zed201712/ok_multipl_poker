# 21 點對局畫面

路由 `/blackjack` 的畫面：載入中、對局中的牌桌（上方回合數與牌堆、下方自己的手牌與要牌／停牌按鈕）、圍坐的最多 5 位對手、牌桌內可開關的上回合結果，以及 5 回合後的結算。外框、牌桌、頭像沿用接龍（見 [sevens-board.md](sevens-board.md)）；規則見 [blackjack-rules.md](blackjack-rules.md)。

## 相關檔案
- `lib/play_session/blackjack_play_session_screen.dart` — 外框：背景圖、`BlackjackBoardWidget`、右下設定按鈕
- `lib/play_session/blackjack_board_widget.dart` — 進房／單機開局、載入中畫面、對局版面與對手座位位置（`blackjackSeatSlots`）、結算面板（`blackjackResultRows`）、慶祝效果
- `lib/play_session/blackjack_play_area.dart` — 牌桌內的內容：回合數與牌堆、上回合按鈕與結果（`BlackjackRoundResult`）、提示橫幅、自己的手牌與點數、要牌／停牌按鈕
- `lib/play_session/opponent_seat.dart` — 對手座位，21 點用 `OpponentSeat.blackjack`

共用元件（`GameTable`、`GameTableTheme`、`OpponentSeat`、`TurnLabel`、`PlayerAvatarWidget`、`GameResultPanel`、牌圖）見 [big-two-board.md](big-two-board.md#共用元件)。

## 行為

### 外框與進場
- 外框（背景圖、30% 黑色遮罩、右下齒輪 push `/settings`）與進場、載入中畫面和接龍相同，見 [sevens-board.md](sevens-board.md#外框與進場)。
- 主選單有「21點」按鈕（`blackjack.title`），導到等待畫面 `/match?game=blackjack`（見 [room.md](room.md)）。

### 對局版面
設計解析度、牌桌、自己的頭像與「輪到你了」的位置都和接龍相同（見 [big-two-board.md](big-two-board.md#對局版面)），對手座位的排法與牌桌內容不同：

```
┌──────────────────────── 896 × 414 ─────────────────────────┐
│ ░░░░░░  [上左]       [上中]        [上右]     ░░░░░░░░░░░ │
│ ░░░░░ ╭──────────────── 牌桌 ───────────────────╮ ░░░░░░░ │
│ [左]  │ [上回合]   第 2 / 5 回合   🂠             │ [右]    │
│ ░░░░░ │  第 1 回合結果                           │ ░░░░░░░ │
│ ░░░░░ │  [A 20 +1] [B 爆 24] [C 18]              │ ░░░░░░░ │
│ ░░░░░ │      [提示橫幅]                           │ ░░░░░░░ │
│ [我]  │   7 / 17   ▯▯        [要牌] [停牌]        │ ░░░░░░░ │
│總分 1 │                                          │ ░░░░░░░ │
│[輪到你了]                                                    │
└───────┴─────────────────────────────────────────┴─────────┘
```

### 對手座位
- 對手依座位順序取自己之後的玩家（第 1 位是自己的下一位；單機的電腦玩家也坐在這裡），位置依對手人數：

| 對手人數 | 第 1 位 → 最後一位 |
|---|---|
| 1 | 上中 |
| 2 | 上中、左 |
| 3 | 右、上中、左 |
| 4 | 右、上右、上左、左 |
| 5 | 右、上右、上中、上左、左 |

  1–3 位和大老二相同（見 [big-two-board.md](big-two-board.md#對手座位opponentseat)）。左、右座位的位置與接龍相同；上方一列高 60，在牌桌寬度內平分三欄，上左、上中、上右各置中在一欄。
- 底色與大老二相同。
- 數字一行：手牌張數、點數、總分（例如「▯ 3 ・ 17 ・ ★ 2」）。不畫對手的牌。
- 座位最上方一行與外框：
  - 這回合還沒停、這一步還沒決定：「考慮中」（`blackjack.status_thinking`，`currentTurn` 色），頭像加 `currentTurn` 外框、名稱 `currentTurn` 色（同大老二的「出牌中」）。
  - 這一步已決定：「已決定」（`blackjack.status_decided`，`onTable` 色）；看不到他決定要牌還是停牌。
  - 這回合已停：最上方一行改成有底色的圓角徽章（內距左右 8、上下 2），留到回合結束：
    - 爆牌：「爆牌 N」（`blackjack.status_bust_points`），牌桌配色（`GameTableTheme`）的 `error` 底、`onError` 字；頭像淡化成 40% 不透明（文字不淡化）。
    - 21：「21」（`blackjack.status_21`），`currentTurn` 底、`onCurrentTurn` 字。
    - 停牌：「停牌 N」（`blackjack.status_stand_points`），`onTable` 底、`table` 字。
  - 徽章出現時從 1.4 倍縮回原大小，0.3 秒。

### 牌桌上方：回合數與牌堆
- 牌桌上方中央：「第 N / 5 回合」（`blackjack.round`），右邊一張牌背代表牌堆（發牌動畫的起點）。

### 自己的區域
- 手牌在牌桌下方置中，不重疊，依拿到的順序排。手牌左邊顯示點數；軟牌寫成「小 / 大」（例如 A+6 寫「7 / 17」），爆牌寫「爆 24」（`blackjack.bust_points`）用牌桌配色的 `error` 色。
- 頭像下方：「輪到你了」（`TurnLabel`，這回合還沒停、這一步還沒決定時顯示），再下面是總分「總分 N」（`blackjack.my_score`）。
- 這回合還沒停、這一步還沒決定時，手牌右邊顯示「要牌」（`blackjack.hit`，主要按鈕）與「停牌」（`blackjack.stand`，次要按鈕），用牌桌上的按鈕配色（`GameTableTheme`）。其他時候那裡放同樣大小的空白，手牌不跳動。
  - 按下其中一個後兩個按鈕都鎖住（不再送出），等自己在 `participants` 裡的狀態變了，或送出失敗，才解鎖。
- 提示橫幅（手牌上方）：
  - 要決定時：「要牌還是停牌？」（`blackjack.hint_decide`）
  - 這一步已決定、這回合還沒停：「等其他玩家…」（`blackjack.hint_waiting`）
  - 這回合已停：依手牌「你爆牌了」（`blackjack.hint_you_bust`）、「21！」（`blackjack.hint_you_21`）或「你停牌了」（`blackjack.hint_you_stand`）

### 動畫
- 發牌：某位玩家的 `cards` 多了一張時，新牌從牌堆飛到自己的手牌或那位對手的座位，0.3 秒；同一步好幾個人要牌時同時飛。每回合開始的兩張也一樣。第一次顯示時不播。

### 回合結果
- 牌桌內、回合數那一排下方、提示橫幅上方，放上回合的結果，不擋牌桌內的操作。內容取自 `lastRound`：
  - 標題「第 N 回合結果」（`blackjack.round_result`，N 是剛結束的回合，即 `round - 1`）；所有人都爆牌時標題後面接「沒有人得分」（`blackjack.no_one_scored`）。
  - 每人一格，依座位順序左到右排，放不下換行（最多 6 人兩排）：名稱、點數（爆牌寫「爆 N」），得分的人後面寫「+1」並加 `currentTurn` 色框。不放牌。
- 開關：回合數那一排的最左邊有「上回合」按鈕（`blackjack.last_round`，次要按鈕、歷史圖示），點一下打開或關掉結果。
  - 一進畫面是打開的；`round` 增加時（每回合結束）自動打開，不管之前有沒有關掉。
  - `lastRound` 為空（第 1 回合還沒結束）時，按鈕和結果都不顯示。
- 第 5 回合結束直接進結算，不另外顯示回合結果。

### 結算與慶祝
- 遊戲狀態由 playing 變為 finished 時，自己是名次 1 才在 0.5 秒後放全螢幕彩帶並播放 `congrats` 音效，持續 2 秒。
- 牌桌中央顯示[結算面板](result-panel.md)，取代牌桌內的內容。每列：
  - 名次：[blackjack-rules.md](blackjack-rules.md#結束與名次) 的名次，同分同名次。
  - 牌：第 5 回合的牌；數字：總分。
  - 電腦玩家不用請求重開。
