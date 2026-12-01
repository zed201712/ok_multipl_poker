# 大老二電腦玩家

單機模式中的電腦玩家（`bot_1`–`bot_3`）如何決定出牌、pass 與重開。使用者看到的是電腦玩家在輪到它時約 0.3 秒後自動出牌或 pass，遊戲結束後自動同意重開。

## 相關檔案
- `lib/multiplayer/big_two_ai/big_two_ai.dart` — 電腦玩家介面：`aiUserId`、`updateState(gameState, roomState)`、`dispose()`
- `lib/multiplayer/big_two_ai/big_two_play_cards_ai.dart` — 唯一的實作 `BigTwoPlayCardsAI`：觸發時機與出牌策略
- `lib/game_internals/big_two_delegate.dart` — 策略用到的查詢函式（`getPlayablePatterns`、`getPlayableCombinations`、`getAllPlayableCombinations`）與規則

## 行為

### 適用範圍
- 只存在於單機模式：`FirestoreBigTwoController` 建立 3 個 `BigTwoPlayCardsAI`，透過 `BotContext` 驅動（見 [bot-mode.md](bot-mode.md)）。線上模式沒有電腦玩家。
- 與線上 2 人局補位的「虛擬玩家」不同：虛擬玩家不做任何決策，靠 `hasPassed` 恆為 `true` 被跳過（見 [big-two-rules.md](big-two-rules.md)）。
- 電腦玩家直接呼叫 `BigTwoDelegate.processAction` 算出新狀態，再交給 `onAction`（`BotContext.updateStateAndAddStream`）。

### 觸發時機
- 控制器只在「輪到這個 bot」或「遊戲已結束」時呼叫它的 `updateState`。
- 遊戲進行中且 `currentPlayerId == aiUserId`：
  - 若正在處理上一個回合（`_isProcessingTurn`）→ 忽略這次通知。
  - 否則等 300 ms；期間已 `dispose` 或快照中的 `currentPlayerId` 不是自己 → 放棄。
  - 手牌為空 → 不動作。
  - 呼叫 `findBestMove`：有結果送 `play_cards`，`null` 送 `pass_turn`。
  - 執行中拋出的例外只記 log，不重試；結束後解除 `_isProcessingTurn`。
- 遊戲結束且自己不在 `restartRequesters`：等 100 ms 後送 `request_restart`。
- `dispose()` 後不再有任何動作。

### 出牌策略（`findBestMove`）
手牌先依大老二大小排序（3 → 2，同點數 ♣ → ♠）。

**第一手**（`state.isFirstTurn`）
- 取所有合法組合（`getAllPlayableCombinations`），只留下包含「自己手上最小那張」的組合，**隨機**選一個。
- 輪到電腦玩家出第一手時，它就是起始玩家，自己最小的牌即規則要求的那張。
- 沒有符合的組合 → 回傳 `null`（pass）。

**其他回合**
- 依下列優先順序，找第一個「目前可出」且有候選組合的牌型：

  同花順 → 鐵支 → 葫蘆 → 順子 → 對子 → 單張

- 「目前可出」的牌型：自由出牌時全部；鎖定同花順時只有同花順；其他鎖定時為鎖定牌型 + 同花順 + 鐵支（`getPlayablePatterns`）。
- 候選組合要能壓過桌面（`getPlayableCombinations`；與鎖定同牌型時再用 `isBeating` 過濾一次）。
- 在該牌型中選候選清單的**第一個**：單張、對子即手上能出的最小者；五張牌型是依排序後手牌產生組合的第一個，不保證是最小的五張組合。
- 都沒有 → `null`（pass）。

由此產生的可觀察行為：
- 自由出牌時一定會出牌（至少有單張），而且優先出張數多、牌型大的組合。
- 跟牌時只要手上有炸彈，即使桌面只是單張或對子，也會先丟同花順或鐵支。
- 跟牌時打不過就 pass。

## 已知問題
- 五張牌型「選第一個候選」不是真正的最小組合（例如葫蘆可能帶較大的對子、鐵支的單張不一定最小）。`lib/multiplayer/big_two_ai/big_two_play_cards_ai.dart:151`
- 跟牌時炸彈優先於同牌型，會用炸彈壓小單張／對子，策略上浪費。`lib/multiplayer/big_two_ai/big_two_play_cards_ai.dart:124`
- 決策用的是觸發當下的狀態快照，300 ms 等待期間只比對快照本身的 `currentPlayerId`，不會察覺之後的狀態變化（程式註解假設由 `BotContext` 保證）。`lib/multiplayer/big_two_ai/big_two_play_cards_ai.dart:72`
