# Poker 99 對局畫面

路由 `/poker99` 的畫面：開局前配對房間；對局中顯示對手、最後出的牌、目前總點數與自己的手牌，選一張牌後按功能按鈕出牌；結束時顯示結算面板。規則本身見 [poker-99-rules.md](poker-99-rules.md)。

## 相關檔案
- `lib/play_session/poker_99_play_session_screen.dart` — 外框：遊戲背景、`Poker99BoardWidget`、右下設定按鈕。
- `lib/play_session/poker_99_board_widget.dart` — 配對畫面、對局三列佈局、功能按鈕、結算面板、慶祝動畫。
- `lib/play_session/show_only_card_area_widget.dart` — 唯讀顯示一組牌（這裡用來顯示最後出的牌）。

共用元件（`GameTable`、`SelectablePlayerHandWidget`、`TurnLabel`、`PlayerAvatarWidget`、`CardContainer`、牌圖）見 [big-two-board.md](big-two-board.md)。

## 行為

### 外框（`Poker99PlaySessionScreen`）
- 背景圖取自目前牌組主題的 `gameBackgroundImagePath`（`poker_99_play_session_screen.dart:47-48`）。
- 棋盤下方靠右有設定圖示，點擊 push `/settings`（`poker_99_play_session_screen.dart:60-71`）；設定見 [settings.md](settings.md)。

### 開局前（配對）
狀態為 null 或 `matching` 時顯示配對畫面，依本地狀態切換（`poker_99_board_widget.dart:148-162, 460-497`）：

| 本地狀態 | 顯示 | 操作 |
|---|---|---|
| idle | 「準備」文字 | 「配對房間」→ 進入 waiting 並 `matchRoom()`；「離開」 |
| waiting | 「配對中… 玩家: N」＋轉圈 | 無；收到第一筆房間狀態後轉為 inRoom |
| inRoom | 「配對中… 玩家: N」 | 「開始」→ `startGame()`；「離開」 |

- 「離開」：`leaveRoom()` 並回到 `/`（`poker_99_board_widget.dart:503-512`）。
- 只有自己一人按「開始」時會改開電腦對戰，見 [bot-mode.md](bot-mode.md)；房間行為見 [room.md](room.md)。

### 對局中佈局
畫面以 896×414 設計尺寸等比縮放（`poker_99_board_widget.dart:37`）。背景插圖上鋪一張牌桌（`GameTable`，位置與大老二相同：左 104、上 64、寬 688、高 344），內容分三列：對手列高 64（到牌桌上緣）；自己列高 224，內容在牌桌內（距牌桌左右與下緣各 16，即左右 120、距畫面下緣 22）；中央列佔其餘高度：

1. **對手列**：依座位順序從自己的下一位開始排列其他玩家（不隨反轉改變排列）。每位顯示頭像、名稱、手牌張數（`poker_99_board_widget.dart:526-598`）。
   - 座位是實心牌桌色（`GameTableColors.table`）底、`onTable` 字與圖示，見 [design-system.md](design-system.md#牌桌)。
   - 名稱顏色：目前出牌者 = `currentTurn`；下一位出牌者（`nextPlayerId()`）= `nextTurn`；其他 = `onTable`。
2. **中央列**：左邊是最後出的牌（`lastPlayedHand`，尚未有人出牌時為空），右邊是「目前分數」與大字的 `currentScore`；分數 > 90 時數字變紅（`poker_99_board_widget.dart:204-236`）。
3. **自己列**：功能按鈕與手牌，由下往上排，用牌桌上的按鈕配色（`GameTableTheme`）。自己的頭像（取自設定的頭像編號）與輪次標籤在左下角牌桌外（距左邊與下緣 8），由上到下排（`poker_99_board_widget.dart:238-267, 271-282`）。
   - 輪到自己：`currentTurn` 底、`onCurrentTurn` 字「輪到你」。
   - 自己是下一位：`nextTurn` 底、`onNextTurn` 字「下個出牌」。
   - 其他情況：標籤不可見（佔位維持高度）。

### 選牌與出牌
- 手牌只能單選：選到第二張時自動只保留最後選的那張（`poker_99_board_widget.dart:250-254`）。
- 不是自己的回合或沒選牌時，按鈕區只放 32 高的空白佔位，避免手牌跳動（`poker_99_board_widget.dart:312-314`）。
- 輪到自己且選了牌時，依選中的牌顯示按鈕（`poker_99_board_widget.dart:360-398`）：

| 選中的牌 | 按鈕 |
|---|---|
| 鬼牌 | `99`、`0`、每位尚有手牌的對手一顆「指定 名稱」、「反轉」、「跳過」 |
| K | `99` |
| Q | `+20`、`-20` |
| J | 「跳過」 |
| 10 | `+10`、`-10` |
| 5 | 每位尚有手牌的對手一顆「指定 名稱」 |
| 4 | 「反轉」 |
| 黑桃 A | `0` |
| 其他 A | `+1` |
| 其他牌 | `+面值` |

- 按鈕會預先算出結果分數，超過 99 時按鈕停用（`poker_99_board_widget.dart:319-331`）。
- 按下按鈕：送出 `Poker99PlayPayload`（該牌、action、value、targetPlayerId）並清空選取（`poker_99_board_widget.dart:336-344`）。不合法的出牌由規則端忽略，畫面不提示。
- 按鈕多時可橫向捲動。

### 結算
- 狀態由 playing 變為 finished 時：0.5 秒後顯示彩帶並播放 `congrats` 音效，2 秒後收起（`poker_99_board_widget.dart:101-103, 408-425`）。
- finished 時右下浮出半透明面板（`poker_99_board_widget.dart:301-303, 431-458`）：
  - 「贏家: {winner}\n重新開始: {已請求人數} / {總人數}」。
  - 「重新開始」→ `restart()`；所有人都請求後重新發牌（見 [poker-99-rules.md](poker-99-rules.md)）。
  - 「離開」→ `endRoom()` 並回到 `/`。

## 已知問題
- 慶祝彩帶與音效對所有人播放，包含輸家（`lib/play_session/poker_99_board_widget.dart:101-103`）。
- 測試模式下把錯誤訊息寫進 `_debugTextController`，但這個控制器沒有顯示在畫面上，且 delegate 從不發出錯誤（`lib/play_session/poker_99_board_widget.dart:72-77`）。
- 結算面板先用 `getParticipantByID(winner)` 找名稱，但 `winner` 存的是名稱字串，永遠找不到，實際靠 fallback 顯示原字串（`lib/play_session/poker_99_board_widget.dart:440`）。
- 結算面板與配對畫面的兩個「離開」按鈕文字相同，但一個呼叫 `endRoom()`、一個呼叫 `leaveRoom()`（`lib/play_session/poker_99_board_widget.dart:503-523`）。
- `Poker99PlaySessionScreen._playerWon` 與 `_duringCelebration` 從未被觸發，外框的彩帶永遠不顯示（`lib/play_session/poker_99_play_session_screen.dart:100-119`）。
- 單選是在 build 中用 `Future.microtask` 修正選取，會先以多選狀態渲染一幀（`lib/play_session/poker_99_board_widget.dart:250-254`）。
