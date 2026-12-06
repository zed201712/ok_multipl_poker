# 結算面板

所有遊戲（大老二、Poker 99、接龍、21點）對局結束時共用的結算面板：每位玩家一列，依名次由上到下，可以重新開始或離開。名次由各遊戲的規則決定，見各遊戲的「結算」一節。

## 相關檔案
- `lib/play_session/game_result_panel.dart` — 面板、結算列 `ResultRow`、排序 `orderForViewer`
- `lib/play_session/big_two_board_widget.dart`、`poker_99_board_widget.dart`、`sevens_board_widget.dart`、`blackjack_board_widget.dart` — 各自把遊戲狀態轉成結算列（`bigTwoResultRows`、`poker99ResultRows`、`sevensResultRows`、`blackjackResultRows`）

## 行為

### 位置與外觀
- 遊戲狀態是 finished 時，面板置中顯示在牌桌上，蓋住牌桌內的內容；太大時等比縮小。
- 面板用牌桌色的 `CardContainer`，每列寬 360：名稱、名次 1 的「贏」（`game.win`）、牌（小牌面，可換行）、右邊的數字。各遊戲每列放什麼見各遊戲的「結算」。
- 名次 1 的每一列都標「贏」並加 2 px 的 `currentTurn` 色框。

### 排序（`orderForViewer`）
依序比，前一項分出高低就不再往下比：
1. 名次小的在前。
2. 同名次時自己在前。
3. 保持各遊戲給的順序。

例：大老二 3 人，Alice 贏，Bob、Carol 同是第 2 名 → Bob 看到 Alice、Bob、Carol；Carol 看到 Alice、Carol、Bob。

### 有人離開
- **已離開**：在牌局的玩家裡、不是電腦玩家、但已不在房間的 `participants` 裡（他按了「離開」，見 [room.md](room.md)「離開房間」）。房間成員來自遊戲狀態的 `roomMemberIds`（見 [turn-based-sync.md](turn-based-sync.md)）；單機模式沒有房間成員，沒有人算已離開。
- 已離開的人那列文字變淡（不透明度 0.5），名稱後標「已離開」（`game.left`），位置照名次不變。
- 有任何人已離開時「重新開始」失效（文字不變）。

### 按鈕
- 「重新開始」（`game.restart`）送重開請求；旁邊顯示「已請求人數 / 真人數」（真人數不含電腦玩家與虛擬玩家）。
- 「離開」（`leave`）呼叫遊戲控制器的 `leaveRoom` 後導回 `/`。房間裡的其他人留在結算畫面，見上一節。
