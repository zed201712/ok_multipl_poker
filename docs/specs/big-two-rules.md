# 大老二規則

大老二（Big Two）的牌、牌型、比大小、發牌、出牌／pass、回合與勝負判定。規則由 `BigTwoDelegate` 在每次動作時計算新的 `BigTwoState`，所有客戶端看到的都是這份狀態。

## 相關檔案
- `lib/game_internals/playing_card.dart` — 撲克牌實體、字串／JSON 表示、建立牌組（Poker 99 共用）
- `lib/game_internals/card_suit.dart` — 花色列舉、符號與紅黑色（Poker 99 共用）
- `lib/game_internals/big_two_card_pattern.dart` — 合法牌型列舉與序列化字串
- `lib/game_internals/big_two_deck_utils_mixin.dart` — 點數／花色大小、牌型判定、搜尋與比大小
- `lib/game_internals/big_two_delegate.dart` — 開局、處理 `play_cards`／`pass_turn`／`request_restart`、回合推進；另提供電腦玩家用的查詢函式
- `lib/entities/big_two_state.dart`、`lib/entities/big_two_player.dart` — 對局狀態與玩家資料
- `lib/multiplayer/firestore_big_two_controller.dart` — 大老二的控制器：送出動作、建立電腦玩家

## 行為

### 牌的表示（Poker 99 共用）
- `PlayingCard(suit, value)`：`value` 1–13，A=1、J=11、Q=12、K=13；`value == 0` 為鬼牌（只有 `createDeck54()` 會產生，大老二不用）。
- 字串代碼：花色字母 + 數字，`C`=♣、`D`=♦、`H`=♥、`S`=♠，例如 `C3`、`S1`（♠A）、`H13`（♥K）。`BigTwoState` 與 `BigTwoPlayer` 內的牌一律存成這種字串。
- JSON：`{suit: <int>, value: <int>}`，`suit` 用 `internalRepresentation`：clubs=1、spades=2、hearts=3、diamonds=4。
- `toString()`：花色符號 + A/J/Q/K/數字，例如 `♠10`、`♥A`；鬼牌為 `Joker`。
- 花色顏色：♠♣ 黑、♥♦ 紅。
- `createDeck()`：52 張（無鬼牌）並洗牌。

### 大小
- 點數：3 < 4 < … < K < A < 2（A 視為 14、2 視為 15）。
- 花色：♠ > ♥ > ♦ > ♣。
- 單張比較：先比點數，同點數再比花色。

### 牌型
只有下列 6 種；**沒有同花（Flush）**，其他張數或組合一律不合法。

| 牌型 | 張數 | 判定 | 同牌型比較 |
|---|---|---|---|
| 單張 `Single` | 1 | 任一張 | 單張比較 |
| 對子 `Pair` | 2 | 兩張同點數 | 比兩張中較大的那張（含花色） |
| 順子 `Straight` | 5 | 5 個連續點數，見下 | 先比等級，再比最大的那張（含花色） |
| 葫蘆 `Full House` | 5 | 3 張同點 + 2 張同點 | 只比三張那組的點數 |
| 鐵支 `Four of a Kind` | 5 | 4 張同點 + 任意 1 張 | 只比四張那組的點數 |
| 同花順 `Straight Flush` | 5 | 順子且 5 張同花色 | 同順子 |

- 五張牌同時符合多種時的判定順序：同花順 → 鐵支 → 葫蘆 → 順子。
- 合法順子以 A-2-3-…-K-A 為環，不繞過 A：A-2-3-4-5、2-3-4-5-6、3-4-5-6-7 … 9-10-J-Q-K、10-J-Q-K-A。J-Q-K-A-2、Q-K-A-2-3、K-A-2-3-4 不合法。
- 順子等級：A-2-3-4-5 最小（0），2-3-4-5-6 最大（2），其餘為 1。同等級再比「最大的那張」（依大老二點數＋花色排序後的最後一張，所以 A-2-3-4-5 與 2-3-4-5-6 比的是那張 2）。
- 牌型的序列化字串即顯示名稱：`Single`、`Pair`、`Straight`、`Full House`、`Four of a Kind`、`Straight Flush`。

### 壓牌規則（`checkPlayValidity`）
`lockedHandType` 是本輪目前要跟的牌型。

| 本輪鎖定 | 可以出 |
|---|---|
| 空（自由出牌） | 任何合法牌型 |
| 同花順 | 只有更大的同花順 |
| 鐵支 | 更大的鐵支，或任何同花順 |
| 其他（單張／對子／順子／葫蘆） | 同牌型且更大；或任何鐵支、任何同花順（炸彈，可壓單張與對子） |

- 葫蘆不能壓順子、順子不能壓葫蘆（五張牌型之間不互壓，只有炸彈例外）。
- 出炸彈後 `lockedHandType` 變成炸彈的牌型，下家要依炸彈來跟。

### 開局（`initializeGame`）
- 座位取自房間 `room.seats`；`room.randomizeSeats` 為真時先洗亂。
- 座位 ≤ 2 時補「虛擬玩家」到 3 個座位，uid 為 `virtual_player1`、`virtual_player2`…。虛擬玩家有手牌但永遠不出牌：`hasPassed` 恆為 `true`、名稱為 uid、頭像沿用房間第一位參與者。
- 發牌：每人 `floor(52 / 座位數)` 張，依座位順序從洗好的牌切。

| 座位數 | 每人 | 餘牌 |
|---|---|---|
| 3（含虛擬玩家） | 17 | 1 張給起始玩家（共 18 張） |
| 4 | 13 | 無 |

- 起始玩家：持有「所有非虛擬玩家手牌中最小的一張」的人（有 ♣3 就是 ♣3）。虛擬玩家手上的牌不算。
- 餘牌（第 `座位數 × 每人張數` 張）只發 1 張，加給起始玩家後該玩家手牌依大小排序。
- 單機模式由 1 位使用者 + 3 個電腦玩家組成 4 個座位，見 [bot-mode.md](bot-mode.md)；房間人數見 [room.md](room.md)。

### 第一手
- `isFirstTurn`：`lastPlayedHand`、`deckCards`、`discardCards` 皆為空（開局或重開後）。
- 第一手必須是合法牌型，且包含「非虛擬玩家手牌中最小的一張」（每次出牌時以當下手牌重新計算）。

### 出牌（`play_cards`，payload `{cards: [字串代碼]}`）
依序檢查，任一不通過就回傳原狀態（不報錯）：
1. 遊戲尚未有贏家、且送出者是 `currentPlayerId`。
2. 送出的每張牌都在該玩家手上。
3. 第一手規則、牌型合法、壓牌規則。

通過後：
- 從手牌移除這些牌；原本的 `lastPlayedHand` 移到 `deckCards` 前端；`lastPlayedHand` = 這次的牌、`lastPlayedById` = 出牌者、`lockedHandType` = 這次的牌型。
- 手牌出完 → `winner` = 出牌者，`seats` 移除虛擬玩家，不再推進回合。
- 否則推進回合（見下）。出牌不會重置其他人的 `hasPassed`。

### Pass（`pass_turn`）
- 送出者必須是 `currentPlayerId`，且 `lastPlayedById` 不是自己。
- 該玩家 `hasPassed = true`、`lastPlayedById` 設為該玩家、`passCount` = 目前 `hasPassed` 的人數（含虛擬玩家），然後推進回合。
- 本輪 pass 過的玩家直到新一輪開始前都會被跳過。
- 第一手不能 pass 只由畫面擋（Pass 按鈕停用），規則層沒有檢查，見「已知問題」。

### 回合推進與新一輪（`_nextTurn`）
- 下一位：從目前玩家沿 `seats` 順時針找第一個 `hasPassed == false` 的人。
- `passCount >= 座位數 - 1` 或找不到下一位 → 新一輪：
  - 所有非虛擬玩家 `hasPassed = false`，`passCount` 重算（= 虛擬玩家數）。
  - `lockedHandType` 清空（下一位自由出牌）。
  - `lastPlayedHand` + `deckCards` 全部移入 `discardCards`，兩者清空。
- 下一位仍是用「重置前」的 `hasPassed` 算出，所以通常是本輪最後出牌的人取得自由出牌。

```
出牌/pass → 找下一位未 pass 者 → passCount ≥ 座位數-1？
                                   ├─ 否：換下一位，鎖定牌型不變
                                   └─ 是：新一輪（清鎖定、桌面牌進棄牌堆、重置 pass）
```

### 勝負與重開
- 第一個出完手牌的玩家獲勝，遊戲狀態轉為 finished（同步機制見 [turn-based-sync.md](turn-based-sync.md)）。
- 有贏家後只接受 `request_restart`：送出者加入 `restartRequesters`；人數 ≥ 非虛擬玩家數時以同一個房間重新 `initializeGame`（重新洗牌、重新決定起始玩家）。

### BigTwoState 欄位
| 欄位 | 意義 |
|---|---|
| `participants` | 所有玩家（含虛擬玩家），順序與開局時的座位相同 |
| `seats` | 座位順序（uid）；有贏家後移除虛擬玩家 |
| `currentPlayerId` | 輪到誰 |
| `lastPlayedHand` | 桌面最上面那手牌；新一輪清空 |
| `lastPlayedById` | 最後一個動作（出牌或 pass）的玩家 |
| `lockedHandType` | 本輪要跟的牌型字串，空字串 = 自由出牌 |
| `passCount` | 目前 `hasPassed` 的人數（含虛擬玩家） |
| `deckCards` | 本輪較早出的牌（被壓在 `lastPlayedHand` 下面） |
| `discardCards` | 已結束各輪的所有牌 |
| `uselessCards`（計算值） | `deckCards + discardCards`，畫面的「棄牌堆」 |
| `winner` | 贏家 uid，`null` = 進行中 |
| `restartRequesters` | 已請求重開的 uid |

### BigTwoPlayer 欄位
| 欄位 | 意義 |
|---|---|
| `uid`、`name`、`avatarNumber` | 身分、顯示名稱、頭像索引（見 [settings.md](settings.md)） |
| `cards` | 手牌字串代碼 |
| `hasPassed` | 本輪是否已 pass；虛擬玩家恆為 `true` |
| `isVirtualPlayer` | 是否為補位的虛擬玩家 |

### 控制器（大老二特有部分）
- Firestore collection 為 `big_two_rooms`；回合同步、配對、離開見 [turn-based-sync.md](turn-based-sync.md)、[room.md](room.md)。
- `playCards(cards)` 送 `play_cards`（牌轉成字串代碼）；`passTurn()` 送 `pass_turn`；`restart()` 送重開請求。
- 建立 3 個電腦玩家 `bot_1`–`bot_3`（名稱 `Bot 1`–`Bot 3`、頭像 1–3），只在單機模式使用；輪到某個 bot 或遊戲結束時把狀態交給它，策略見 [big-two-ai.md](big-two-ai.md)。
- `startGame()`：房間人數 ≤ 1 時離開線上房間、改用單機模式，見 [bot-mode.md](bot-mode.md)。

## 已知問題
- `pass_turn` 會把 `lastPlayedById` 改成 pass 的人，使「取得出牌權者不能 pass」的檢查幾乎不會成立；新一輪自由出牌的玩家仍可以 pass（畫面的 Pass 按鈕也沒擋）。`lib/game_internals/big_two_delegate.dart:250`、`:263`
- 規則層沒有禁止第一手 pass，只靠畫面停用按鈕。`lib/game_internals/big_two_delegate.dart:248`
- 5–6 人時只發 1 張餘牌，其餘餘牌不發也不進棄牌堆（線上房間上限為 6 人）。`lib/game_internals/big_two_delegate.dart:75`
- 牌型不支援同花（Flush）。`lib/game_internals/big_two_card_pattern.dart:4`
- 啟用測試模式時，`processAction` 對不在 `seats` 的送出者做 `indexOfPlayerInSeats(...)!` 會拋例外。`lib/game_internals/big_two_delegate.dart:125`
