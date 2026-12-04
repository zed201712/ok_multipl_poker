# 大老二對局畫面

路由 `/play` 的大老二畫面：配對前的等待介面、對局中的牌桌、圍坐的對手、桌面出牌區、自己的手牌與操作按鈕，以及結束時的結算面板。本文件也描述 Poker 99 共用的牌桌、手牌、牌圖、頭像、背景與標題框元件。

## 相關檔案
- `lib/play_session/play_session_screen.dart` — `/play` 頁面外框：背景圖、設定按鈕、放入 `BigTwoBoardWidget`
- `lib/play_session/big_two_board_widget.dart` — 配對介面、對局版面、按鈕啟用條件、結算面板、慶祝效果
- `lib/play_session/big_two_board_card_area.dart` — 桌面中央：上一手牌、出牌動畫與棄牌堆
- `lib/play_session/opponent_seat.dart` — 對手座位：頭像、名稱、剩餘張數、輪到誰
- `lib/play_session/turn_label.dart` — 自己頭像下的輪次標籤：「輪到你了」、Poker 99 的「下個出牌」（Poker 99 共用）
- `lib/widgets/game_table.dart` — 實心牌桌（共用）
- `lib/play_session/selectable_player_hand_widget.dart` — 按鈕列 + 重疊排列、可點選的手牌（Poker 99 共用）
- `lib/game_internals/card_player.dart` — 本機玩家手牌與已選牌的 `ChangeNotifier`（Poker 99 共用）
- `lib/play_session/playing_card_image_widget.dart` — 主題圖片牌面（共用）
- `lib/play_session/show_only_card_area_widget.dart`、`show_only_card_area_list.dart` — 只顯示、不可互動的牌列（Wrap）與牌格（Grid）（共用）
- `lib/widgets/player_avatar_widget.dart` — 圓形頭像（共用）
- `lib/widgets/background_image_widget.dart` — 全螢幕背景圖（共用，主選單也用）
- `lib/widgets/card_container.dart` — 帶標題標籤的半透明框，標題可放上下左右（共用）
- `lib/play_session/playing_card_widget.dart` — 純文字牌面（只有未使用的舊版面在用）
- `lib/win_game/win_game_screen.dart` — `/play/won` 勝利頁（目前沒有流程會導向）

## 行為

### 頁面外框（`PlaySessionScreen`）
- 背景為目前牌面主題的 `gameBackgroundImagePath`，鋪滿並蓋一層 30% 黑色（主題見 [settings.md](settings.md)）。
- 右下有齒輪圖示，點擊 push `/settings`。

### 配對介面
遊戲狀態為空或 `matching` 時顯示，依本機狀態切換：

| 本機狀態 | 顯示 | 動作 |
|---|---|---|
| idle（初始） | `ready` 文字、`match_room` 按鈕、`leave` 按鈕 | 配對 → 切到 waiting 並呼叫 `matchRoom()` |
| waiting | `game.matching_status`（目前人數）+ 轉圈 | 收到任一狀態更新 → inRoom |
| inRoom | `game.matching_status`（目前人數）、`start` 按鈕、`leave` 按鈕 | 開始 → `startGame()`（只有自己一人時改為單機模式，見 [bot-mode.md](bot-mode.md)） |

- `leave`：狀態回 idle、`leaveRoom()`、回到 `/`（離開房間的效果見 [room.md](room.md)）。
- 進入 playing 後本機狀態重設為 idle，供下次回到配對介面使用。

### 對局版面
以設計解析度 896×414（橫向）繪製，再用 `FittedBox` 等比縮放到螢幕。背景插圖上鋪一張實心牌桌，牌都放在牌桌上；牌桌外是背景插圖、對手座位與自己的頭像。

```
┌──────────────────────── 896 × 414 ─────────────────────────┐
│ ░░░░░░░░░░░░░░░░░░░░   [上：對家]   ░░░░░░░░░░░░░░░░░░░░░░ │
│ ░░░░░ ╭──────────────── 牌桌 ───────────────────╮ ░░░░░░░ │
│ [左：  │          上一手牌         棄牌堆        │ [右：   │
│  上家] │        牌型 · 出牌的人                  │  下家]  │
│ ░░░░░ │ [牌型按鈕 ×6]   [Pass] [取消] [出牌]     │ ░░░░░░░ │
│ [我]  │ ▯▯▯▯▯▯▯▯▯▯▯▯▯（重疊，貼齊下緣）           │ ░░░░░░░ │
│[輪到你了]                                                    │
└───────┴─────────────────────────────────────────┴─────────┘
░ = 背景插圖
```

| 區塊 | 位置（設計座標） |
|---|---|
| 牌桌 | 左 104、上 64、寬 688、高 344 |
| 上方對手 | 上緣置中，高 60（橫向：頭像在左、文字在右） |
| 左、右對手 | 距左右邊 8、上 120、寬 88（直向：由上到下） |
| 桌面出牌區 | 牌桌內上方，寬 688、高 120（上 72） |
| 按鈕列＋手牌 | 在牌桌內，距牌桌左右與下緣各 16（左 120、寬 656、距畫面下緣 22），由下往上排；用牌桌上的按鈕配色（`GameTableTheme`） |
| 自己的頭像與「輪到你了」 | 距左邊與下緣 8 |

### 對手座位（`OpponentSeat`）
- 對手依座位順序取自己之後的玩家（含線上補位的虛擬玩家，顯示名稱為 `virtual_player1` 等）。
- 3 位對手時：自己的上家（第 3 位）坐左、對家（第 2 位）坐上、下家（第 1 位）坐右。不足 3 位時，第 1 位坐上、第 2 位坐左。
- 每個座位有頭像、名稱、牌背圖示 + 剩餘張數；左右座位由上到下排，上方座位頭像在左、文字在右。看不到對手的牌。
- 座位是實心牌桌色（`GameTableColors.table`）底、`onTable` 字與圖示，見 [design-system.md](design-system.md#牌桌)。
- 座位文字的最上方一行（左右座位在頭像上方，上方座位在名稱上方）：輪到該對手時顯示 `game.playing_now`（「出牌中」，`currentTurn` 色）；否則本輪已 pass 時顯示 `pass`（「跳過」，`onTable` 色）；都不是就不顯示。
- 輪到該對手：頭像外加一圈 `currentTurn` 外框，名稱變 `currentTurn` 色。已 pass 又輪到他時照樣如此。不只靠顏色（[UI設計原則.md](../UI設計原則.md) 原則 3）。

### 桌面出牌區（`BigTwoBoardCardArea`）
- 中央：`lastPlayedHand` 不為空時顯示這手牌（預設尺寸，一張張並排），下方一行文字「牌型 · 出牌的人」（牌型取自 `lockedHandType`，為空時只顯示出牌的人；出牌的人取自 `lastPlayedById` 的名稱）。新一輪開始 `lastPlayedHand` 清空，這區消失。
- 右上：`uselessCards`（本輪較早的牌 + 已結束各輪的牌）不為空時顯示一張主題卡背，下方文字 `game.discard_pile`。點擊開對話框（`DiscardPileDialog`），以格狀列出全部棄牌，`common.close` 關閉；樣式見 [design-system.md](design-system.md#棄牌堆-dialoglibplay_sessiondiscard_pile_dialogdart)。
- 出牌動畫：收到的狀態裡 `lastPlayedHand` 和上一次不同時播放，第一次顯示時不播。

| 情況 | 動畫 |
|---|---|
| 新的一手是自己出的 | 從手牌區中央飛到桌面中央，0.3 秒 |
| 新的一手是對手出的 | 從該對手座位飛到桌面中央，0.3 秒 |
| 換下一手或新一輪清空時，前一手 | 從中央移向棄牌堆、縮小並淡出，0.2 秒 |

- 欄位定義見 [big-two-rules.md](big-two-rules.md)。

### 自己的區域
- 左下角（牌桌外，距左邊與下緣 8）由上到下：自己的頭像（使用設定中的 `playerAvatarNumber`，不是對局狀態裡的）、「輪到你了」標籤（輪到自己時 `currentTurn` 底、`onCurrentTurn` 字，否則透明但仍佔位）。
- 按鈕列：牌型按鈕 ×6、Pass、取消、出牌排成一列。
- 手牌：每次狀態更新時依大老二大小排序後重疊顯示（見共用元件 `SelectablePlayerHandWidget`）；點一張切換選取，選取的牌上移 20。

### 按鈕
| 按鈕 | 啟用條件 | 按下 |
|---|---|---|
| 牌型按鈕 ×6（`patterns.<name>`） | 輪到自己，且手上有該牌型、能合法打出的組合 | 已選牌換成「下一個」合法組合；重複按會在所有候選間循環 |
| Pass（`pass`） | 輪到自己，且正在跟牌（不是第一手或自由出牌，規則見 [big-two-rules.md](big-two-rules.md)） | 送 `pass_turn` |
| 取消（`cancel`） | 有選牌 | 清空選牌 |
| 出牌（`play_action`） | 輪到自己，且選的牌符合壓牌規則 | 送 `play_cards`，清空選牌 |

- 「能合法打出」「符合壓牌規則」都用 `BigTwoDelegate.checkPlayValidity`，規則見 [big-two-rules.md](big-two-rules.md)。
- 對局中沒有離開按鈕；只有結算面板有。

### 結算與慶祝
- 遊戲狀態由 playing 變為 finished 時，所有玩家（不分勝負）在 0.5 秒後看到全螢幕彩帶並播放 `congrats` 音效，持續 2 秒。
- finished 期間右下角顯示結算面板：
  - `game.winner_status`：贏家名稱、已請求重開人數 / `participants` 總數。
  - `game.restart`：送重開請求；所有真人都請求後重新發牌開局。
  - `leave`：狀態回 idle、`endRoom()`、回到 `/`（見 [room.md](room.md)）。

### 測試模式
- 設定開啟測試模式時，每次 `processAction` 會把座位、鎖定牌型、上一手、pass 狀態組成除錯文字送進 `ErrorMessageService`（見 [error-messages.md](error-messages.md)），寫入畫面內部的文字控制器。

### 共用元件
- `PlayingCardImageWidget(card, image, {player, width, height})`：白底圓角（8）卡片，主題牌圖（`contain`）鋪滿卡片；左上角墊一塊白底，直排點數與花色：點數粗體、字高為牌寬的 0.26，花色在正下方、字高為牌寬的 0.22（紅色花色用 `redPen`、黑色用 `ink`）。尺寸常數：預設 57.1×88.9、small 寬 40、medium 寬 45、large 寬 80（高度依比例）。傳入 `player` 時可拖曳並播放拖曳音效；大老二畫面不傳。
- `ShowOnlyCardAreaWidget(cards)`：小尺寸牌圖置中 Wrap。`ShowOnlyCardAreaList(cards)`：小尺寸牌圖的 Grid，可捲動。
- `SelectablePlayerHandWidget(buttonWidgets)`：上方一列外部傳入的按鈕（太寬時縮小），下方 8 處開始重疊排列 `CardPlayer.hand`，點擊呼叫 `toggleCardSelection`，選取的牌上移 20。
  - 牌的尺寸 80×124.6（`PlayingCardImageWidget.large`）。
  - 每張露出的寬 = （可用寬 − 牌寬）÷（張數 − 1），上限「牌寬 + 4」（張數少時不重疊）；整手牌一律放進可用寬、置中，不超出牌桌。
  - 露出的寬沒有下限，只要求不蓋住左上角的點數與花色：最寬的「10」連左側留白約 28。手牌最多 18 張（3 人局的起始玩家，見 [big-two-rules.md](big-two-rules.md)「發牌」），在 656 寬裡每張露出約 33.9。超過 13 張時露出的寬低於 48，點擊範圍小於 [UI設計原則.md](../UI設計原則.md) 原則 3 的 48，這是為了讓手牌全部留在牌桌內、一眼看到全部手牌而接受的取捨。
- `GameTable(child)`：圓角 40 的實心牌桌，顏色取自 theme 的 `GameTableColors.table`（見 [design-system.md](design-system.md)）。
- `GameTableTheme(child)`：讓 child 裡的按鈕用牌桌上的配色（見 [design-system.md](design-system.md)「牌桌」）。牌桌上有按鈕的區塊都包在裡面。
- `CardPlayer`：`hand`、`selectedCards`；`replaceWith`（換整手牌）、`toggleCardSelection`、`setCardSelection`，每次變更都通知監聽者。
- `PlayerAvatarWidget(avatarNumber, size = 40)`：白框圓形頭像，圖片取自 `settings.avatarList[avatarNumber]`（見 [settings.md](settings.md)）。
- `BackgroundImageWidget(imagePath, child)`：圖片 cover 鋪滿 + 30% 黑色遮罩 + child。
- `CardContainer(title, position, child)`：有 `title` 時在指定方位顯示圓角標籤。

## 已知問題
- 除錯面板 `_debugWidgets` 沒有被放進畫面，測試模式的除錯文字與 get/set 狀態功能看不到。`lib/play_session/big_two_board_widget.dart:498`
- 結算面板的重開人數分母用 `participants.length`，含虛擬玩家（2 人局顯示 x / 3，但 2 人同意就會重開）。`lib/play_session/big_two_board_widget.dart:360`
- 結算面板的結束按鈕文字與配對介面的離開按鈕同為 `leave`，但行為是 `endRoom()`。`lib/play_session/big_two_board_widget.dart:482`
- 換手牌（`replaceWith`）不清空 `selectedCards`；重開後舊的選牌可能殘留。`lib/game_internals/card_player.dart:47`
- `CardPlayer.maxCards`（預設 13）沒有任何地方使用；大老二 3 人局依規則手牌可達 18 張。`lib/game_internals/card_player.dart:23`
- `PlaySessionScreen._playerWon` 沒有被呼叫，`WinGameScreen`（`/play/won`）沒有流程會進入。`lib/play_session/play_session_screen.dart:118`
- `PlayerAvatarWidget` 不檢查索引範圍，`avatarNumber` 超出 `avatarList` 會拋例外。`lib/widgets/player_avatar_widget.dart:19`
