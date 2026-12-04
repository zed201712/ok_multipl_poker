# 接龍對局畫面

路由 `/sevens` 的畫面：配對、對局中的牌桌與四列接龍、圍坐的對手、自己的手牌與蓋牌，以及結束時的結算。玩家座位、牌桌、頭像沿用大老二；桌面、出牌、蓋牌、結算依 `explain/images/接龍/接龍-提案.png`。規則見 [sevens-rules.md](sevens-rules.md)。

## 相關檔案
- `lib/play_session/sevens_play_session_screen.dart` — 外框：背景圖、`SevensBoardWidget`、右下設定按鈕
- `lib/play_session/sevens_board_widget.dart` — 配對介面、對局版面、出牌／蓋牌操作、結算面板、慶祝效果
- `lib/play_session/sevens_play_area.dart` — 牌桌內的內容：四列接龍、提示橫幅、「蓋牌」按鈕、手牌與選牌
- `lib/play_session/sevens_table_grid.dart` — 桌面中央的四列接龍與出牌動畫
- `lib/play_session/sevens_result_panel.dart` — 結算面板
- `lib/play_session/opponent_seat.dart` — 對手座位，接龍用 `OpponentSeat.sevens`

共用元件（`GameTable`、`GameTableTheme`、`OpponentSeat`、`SelectablePlayerHandWidget`、`TurnLabel`、`PlayerAvatarWidget`、`DiscardPileDialog`、牌圖）見 [big-two-board.md](big-two-board.md#共用元件)。

## 行為

### 外框與配對
- 外框（背景圖、30% 黑色遮罩、右下齒輪 push `/settings`）與配對介面（idle → waiting → inRoom、開始、離開）和大老二相同，見 [big-two-board.md](big-two-board.md#配對介面)。只有自己一人按「開始」時改開電腦對戰，見 [bot-mode.md](bot-mode.md)。
- 主選單有「接龍」按鈕，`go('/sevens')`。

### 對局版面
設計解析度、牌桌、對手座位、自己的頭像與「輪到你了」的位置都和大老二相同（見 [big-two-board.md](big-two-board.md#對局版面)），只有牌桌內容不同：

```
┌──────────────────────── 896 × 414 ─────────────────────────┐
│ ░░░░░░░░░░░░░░░░░░░░   [上：對家]   ░░░░░░░░░░░░░░░░░░░░░░ │
│ ░░░░░ ╭──────────────── 牌桌 ───────────────────╮ ░░░░░░░ │
│ [左：  │            ┌7┌8──┐ ♠                        │ [右：   │
│  上家] │        ┌5┌6┌7──┐ ♥（上下左右重疊）          │  下家]  │
│ ░░░░░ │          ┌7──┐   ♣ ♦ …                 │ ░░░░░░░ │
│ [我]  │  [提示橫幅]                    [蓋牌]     │ ░░░░░░░ │
│ 蓋2|5分│ ▯▯▯▯▯▯▯▯▯▯▯▯▯（重疊，貼齊下緣）           │ ░░░░░░░ │
│[輪到你了]                                                    │
└───────┴─────────────────────────────────────────┴─────────┘
```

### 對手座位
- 用大老二的 `OpponentSeat`（補位的電腦玩家也坐在這裡），位置、底色、輪到時的 `currentTurn` 外框與名稱、「出牌中」都相同（見 [big-two-board.md](big-two-board.md#對手座位opponentseat)）。
- 數字一行顯示剩餘手牌數與蓋牌數。
- 座位最上方一行：輪到他時「出牌中」；否則他最近一個動作是蓋牌（`lastActionWasCover`）時顯示「蓋牌」（`onTable` 色），留到他下一個動作為止；都不是就不顯示。看不到他蓋了哪張。

### 桌面：四列接龍（`SevensTableGrid`）
只畫已上桌的牌，四列上下、左右都重疊（依 `explain/images/接龍/IMG_5734.PNG`），每張牌的左上角都露出：
- 牌的大小：高 = 可用高 ÷ 2.5，寬 = 高 × 0.72；一整列（A 到 K）放不進可用寬時，改依寬度縮小。
- 左右依點數：7 在正中間，每差 1 點移 0.6 張寬，A 在左、K 在右。
- 上下依花色：♠ ♥ ♣ ♦ 由上到下，每列往下移半張高。
- 疊放：同一列點數大的蓋在點數小的上面，下面的列蓋在上面的列上。
- 牌面：白底，左上角直排點數（粗體）與花色，右下角大花色。
- 沒有牌的位置不畫；選了一張能出的牌時，它要去的位置畫 `tablePrimary` 框線。
- 最後上桌的那張（`lastPlayedCard`）加 `onTable` 框線，直到下一張牌上桌。
- 出牌動畫：`tableCards` 多了一張時，自己出的從手牌區、對手出的從他的座位飛到那張牌的位置，0.3 秒；第一次顯示時不播。

### 自己的區域
- 手牌和 `SelectablePlayerHandWidget` 一樣重疊排列（同一個 `handCardStep`）、選中的抬起，依 [sevens-rules.md](sevens-rules.md#開局initializegame) 的順序排列；因為要變暗與兩段式出牌，由 `SevensPlayArea` 自己排。按鈕列只有「蓋牌」一個按鈕。
- 頭像下方顯示自己的蓋牌數與分數（「蓋 2｜5 分」）；有蓋牌時點擊開 `DiscardPileDialog` 看自己蓋的牌，標籤是「我蓋的牌」（`sevens.my_covered_cards`）。
- 變暗：牌維持不透明，上面蓋一層 45% 的牌桌色（`GameTableColors.table`），下面的牌和桌面不會透上來。
- 不是自己的回合：手牌正常顯示，點了沒反應。

輪到自己時分兩種情況：

| 情況 | 手牌 | 提示 | 操作 |
|---|---|---|---|
| 有能出的牌 | 能出的亮，不能出的變暗、點了沒反應 | 無 | 點一張能出的牌：抬起，桌上它要去的格子加 `tablePrimary` 框線；再點同一張：送 `play_card`；點另一張能出的牌改選那張 |
| 沒有能出的牌 | 全部先變暗 | 手牌上方出現橫幅「沒有能出的牌，選一張蓋掉」 | 點任一張：抬起，上方顯示「+N 分」；按「蓋牌」送 `cover_card`（蓋了收不回，所以要按鈕確認） |

- 「蓋牌」按鈕：只有在沒有能出的牌、且選了一張時才啟用。
- 自己蓋牌時，那張以牌背飛到頭像下方的蓋牌數，0.3 秒。

### 結算與慶祝
- 遊戲狀態由 playing 變為 finished 時，和大老二一樣 0.5 秒後全螢幕彩帶並播放 `congrats` 音效，持續 2 秒。
- 牌桌中央顯示結算面板，依名次（[sevens-rules.md](sevens-rules.md#結束與計分)）每人一列：名稱、翻開的蓋牌（小牌面）、分數；第一名那列標「贏」。
- 面板下方：`game.restart` 送重開請求（顯示已請求人數 / 真人數，電腦玩家不用請求），`leave` 結束房間並回到 `/`（同大老二）。
