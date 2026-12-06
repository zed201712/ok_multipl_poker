# 21 點對局畫面

路由 `/blackjack` 的畫面：載入中、對局中的牌桌（上方回合數與牌堆、下方自己的手牌與要牌／停牌按鈕）、圍坐的最多 5 位對手、每回合結束時停住的回合結果，以及 5 回合後的結算。外框、牌桌、頭像沿用接龍（見 [sevens-board.md](sevens-board.md)）；規則見 [blackjack-rules.md](blackjack-rules.md)。

## 相關檔案
- `lib/play_session/blackjack_play_session_screen.dart` — 外框：背景圖、`BlackjackBoardWidget`、右下設定按鈕
- `lib/play_session/blackjack_board_widget.dart` — 進房／單機開局、載入中畫面、對局版面與對手座位位置（`blackjackSeatSlots`）、停住回合結果（`blackjackHeldView`）、結算面板（`blackjackResultRows`）、慶祝效果
- `lib/play_session/blackjack_play_area.dart` — 牌桌內的內容：回合數與牌堆、提示橫幅、自己的手牌與點數、要牌／停牌按鈕；停住時的回合結果（`BlackjackRoundResult`）與繼續按鈕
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
│ [左]  │            第 2 / 5 回合   🂠             │ [右]    │
│ ░░░░░ │                                          │ ░░░░░░░ │
│ ░░░░░ │                                          │ ░░░░░░░ │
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

### 回合結果（停住）
每回合結束時畫面停在那一回合的結果，按「繼續」才顯示新回合。只停畫面，狀態照常更新（規則見 [blackjack-rules.md](blackjack-rules.md#回合結束)）。

```
╭──────────────────── 牌桌 ────────────────────╮
│                第 2 回合結果                   │
│   Alice   🂧🂭🂤      21     +1                  │
│   Bob     🂩🂨🂦      爆 23                      │
│   我      🂪🂨        18                          │
│                               [ 繼續 ]        │
╰───────────────────────────────────────────────╯
```

- 停住的時機：收到的狀態 `round` 比畫面上的大（回合結束、發了新牌），或由 playing 變成 finished（第 5 回合結束）。第一次顯示時不停。
- 停住時畫面用的是停住那一刻收到的狀態，之後收到的新狀態先不顯示：
  - 牌桌內換成結果（`BlackjackRoundResult`），內容取自 `lastRound`：
    - 標題「第 N 回合結果」（`blackjack.round_result`，N 是剛結束的回合）；所有人都爆牌時標題後面接「沒有人得分」（`blackjack.no_one_scored`）。
    - 每人一列，依座位順序：名稱、那回合的牌（小張）、點數（爆牌寫「爆 N」，`error` 色），得分的人後面寫「+1」並加 `currentTurn` 色框。放不下時整塊等比縮小。
    - 右下是「繼續」（`blackjack.continue`，主要按鈕）；第 5 回合結束時改成「看結算」（`blackjack.see_results`）。
  - 對手座位用那回合的牌顯示：數字一行與最上方的徽章（爆牌／21／停牌 N）同「對手座位」；總分已含這回合的分。
  - 頭像下方不顯示「輪到你了」。
- 按下按鈕：改顯示最新的狀態。新回合的發牌動畫在這時才播。
  - 最新狀態又有更新的回合結果時（停住期間別人打完了下一回合，只有自己起手 21 時可能發生），接著停在那一回合的結果。
- 停住期間別人可以先決定新回合的第一步；所有沒停的人都決定了這一步才生效，所以自己不會被跳過。

### 結算與慶祝
- 第 5 回合的結果按「看結算」後，自己是名次 1 才在 0.5 秒後放全螢幕彩帶並播放 `congrats` 音效，持續 2 秒。
- 按「看結算」後，牌桌中央顯示[結算面板](result-panel.md)，取代牌桌內的內容。每列：
  - 名次：[blackjack-rules.md](blackjack-rules.md#結束與名次) 的名次，同分同名次。
  - 牌：第 5 回合的牌；數字：總分。
  - 電腦玩家不用請求重開。
