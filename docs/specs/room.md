# 房間

玩家在主選單按一款遊戲或「快速配對」後進入共用的等待畫面，自動加入或建立 Firestore 上的房間；三款遊戲共用 `rooms` 集合，房間記錄遊戲種類、參與者與房主（manager）。加入、開始等對房間的變更由房主依序處理其他人送來的請求；只有「離開」是自己用 transaction 把自己移出。房間開打後才進入那款遊戲的遊戲桌。

## 相關檔案
- `lib/main_menu/main_menu_screen.dart` — 主選單：快速配對、大老二、99、接龍，都導到等待畫面。
- `lib/play_session/matching_screen.dart` — 共用的等待畫面：人數、遊戲名、開始、離開；開打時導到遊戲桌。
- `lib/router.dart` — `/match`（等待畫面）、`/play`（大老二）、`/poker99`、`/sevens`、`/settings` 路由。
- `lib/multiplayer/matchmaking.dart` — 不碰 Firestore 的兩個判斷：「我該待哪間」與房主判斷加入。
- `lib/multiplayer/firestore_room_state_controller.dart` — 房間的建立、配對、離開、結束、房主維護，以及請求／回應的讀寫與處理。
- `lib/entities/game_type.dart` — 遊戲種類與各自的人數上限。
- `lib/entities/room.dart`、`participant_info.dart` — 房間文件與參與者資料。
- `lib/entities/room_request.dart`、`room_response.dart`、`room_state.dart` — 請求、回應、與「房間＋請求＋回應」的組合狀態。
- `lib/multiplayer/firestore_room_controller.dart`、`firestore_controller.dart`、`lib/entities/participant.dart` — 舊實作，目前沒有任何地方建立或呼叫（見「未使用的舊實作」）。

## 行為

### 進入點
- 主選單按「快速配對」→ `go('/match')`；按「大老二」「99」「接龍」→ `go('/match?game=big_two|poker_99|sevens')`。
- 等待畫面建立一個 `FirestoreRoomStateController`，呼叫 `startMatching(遊戲種類)`；快速配對傳 `null`。
- 房間變成 `playing` 時，等待畫面依房間的 `gameType` 導到 `/play`、`/poker99` 或 `/sevens`，帶 `?room=<roomId>`；遊戲桌用自己的遊戲控制器直接進這間房，見 [回合制同步](turn-based-sync.md)。遊戲桌沒有帶房號時開單機局，見 [單機模式](bot-mode.md)。
- 使用者身分是 Firebase 匿名登入的 uid。App 啟動時先登入（`main.dart:52`）；控制器建立時若沒有登入使用者會再登入一次。

### 遊戲種類
| `gameType` | 遊戲 | 人數上限 | 路由 |
|---|---|---|---|
| `big_two` | 大老二 | 4 | `/play` |
| `poker_99` | Poker 99 | 6 | `/poker99` |
| `sevens` | 接龍 | 4 | `/sevens` |

### Firestore 結構
房間文件 `rooms/{roomId}`，由 `createRoom` 寫入：

| 欄位 | 內容 |
|---|---|
| `creatorUid`, `managerUid` | 建立者 uid；建立時房主就是建立者 |
| `gameType` | 上表的遊戲種類；快速配對房被指定玩家加入時會改掉 |
| `quickMatch` | 是不是快速配對房 |
| `title`, `matchMode`, `visibility` | 配對開的房固定為 `'Turn Based Game'`、`'turn_based'`、`'public'` |
| `maxPlayers` | 遊戲種類的人數上限；快速房改遊戲時一起改；遊戲中會被改成實際人數，見 [回合制同步](turn-based-sync.md) |
| `state` | `'open'`（等待中）→ `'playing'`（開打），只會由房主從 open 改成 playing |
| `body` | 遊戲狀態 JSON 字串；等待中一律為空，開打後由遊戲桌寫入，格式見 [回合制同步](turn-based-sync.md) |
| `randomizeSeats` | 配對開的房為 `true`，由遊戲 delegate 在開局時決定是否洗座位 |
| `participants` | `[{id, name, avatarNumber}]`，name 與 avatarNumber 取自 [設定](settings.md) |
| `seats` | `[uid]`，與 participants 同步增減；讀取時不使用，`Room.seats` 是由 `participants` 算出來的（`room.dart`） |
| `createdAt`, `updatedAt` | server timestamp；每次 `updateRoom` 都會刷新 `updatedAt` |

子集合：
- `rooms/{roomId}/requests/{id}`：`requestId, roomId, participantId, managerUid, body, createdAt`。
- `rooms/{roomId}/responses/{id}`：`requestId, responseId, roomId, participantId, body, createdAt`。目前沒有程式寫入。

`gameType` 不是上表任何一個值的房間（例如 demo 開的房）不會被配對看到。

### 訂閱
- `startMatching` 之後訂閱 `state == 'open'` 的房間（`roomsStream`），直到自己的房間變成 `playing`、`leaveMatching` 或 `dispose`。遊戲桌不訂閱這個列表。
- `setRoomId(roomId)` 把房間文件、requests、responses 三個串流合成 `RoomState` 推到 `roomStateStream`：
  - requests 只讀 `managerUid == 自己` 的文件。
  - responses 只讀 `participantId == 自己` 的文件。
  - 房間文件不存在時 `room` 為 `null`。
  - `roomId` 為空時推 `null`；未登入時丟例外。
- 控制器每 5 秒執行一次房主維護與配對判斷。

### 配對：我該待哪間
等待中的房間有變動、或每 5 秒，控制器用 `decideRoom`（`matchmaking.dart`）算一次「我該待哪間」，依結果行動。

**活躍**：`updatedAt` 距今 ≤ 30 秒（`updatedAt` 尚未寫入的也算活躍）。不活躍的房間當作不存在。

**排序**：等待中的房間依序比，前一項分出高低就不再往下比：
1. 指定遊戲房 ＞ 快速配對房
2. 人多 ＞ 人少
3. 房號大 ＞ 房號小（字串比較）

**我能接受的房**：
| 我想玩的 | 能接受 |
|---|---|
| 任何遊戲（快速配對） | 所有房 |
| 遊戲 G | G 的指定房；我**不在**裡面的快速房（加入時改成 G，所以要裝得下：人數 < G 的上限） |

我已經在某間指定房的名單裡、而且我能接受它時，「我想玩的」就變成那間的遊戲：快速配對的人進了大老二房之後，不會再被別款遊戲的房拉走。

**候選**：我能接受、而且「我已在名單裡」或「還有空位、沒有被暫時跳過」的房。空位的上限是房間的 `maxPlayers`；要改遊戲的快速房用 G 的上限。

**結果**（取候選中排序最高的那間）：
| 最高的那間 | 行動 |
|---|---|
| 我已經在裡面 | 待在這間（`setRoomId`）；離開我在名單裡的其他房 |
| 別間 | 送加入請求；核准前待在我能接受的原房中排序最高的那間（有的話）；離開我在名單裡、但我不能接受的房（原房核准後下一輪自然離開） |
| 沒有候選 | 離開我在名單裡的所有房，自己開一間：想玩 G 就開 G 的指定房；快速配對就隨機（三款平均）挑一款開快速房 |

- 「離開」用 `leaveRoom`（見下方「離開房間」）。
- 同一時間只會有一筆送出、還沒有結果的加入請求。下列情況**放棄**它，並送一筆 `leave` 給那間，讓房主依序處理後等於沒加入：
  - 那間已經不是最高的候選（例如被拒、滿了、開打、別間變得更高）。
  - 送出後 5 秒還沒出現在那間的名單裡（逾時）。逾時的房會被**暫時跳過**，直到它的 `updatedAt` 變了才再試。
  - 自己的房間變成 `playing`。
- 因為「已經不是最高的候選」或逾時而放棄時，先讀一次那間的文件：我已經在名單裡而且它開打了（我的加入剛好湊滿人數），就改待在那間，不送 `leave`。開打的房不在等待中的列表裡，所以只看列表分不出這種情況。
- 開房後到房間出現在列表之前，不會再開第二間。
- 兩個人看到的資料一樣時，算出的高低也一樣，只有排序低的一邊會動；看到的早晚不同也一樣，因為排序高的一邊永遠不動。

### 房間請求
任何參與者呼叫 `sendRequest(roomId, body)`；`managerUid` 沒給時用目前 `RoomState` 裡的房主。兩者都沒有就丟例外 `targetManagerUid isEmpty.`。

- **房主自己送的請求不寫 Firestore**：若自己是目前房間的房主，產生一個 `isLocal: true`、id 為 `localRequest_<uuid>` 的請求，加進目前 `RoomState.requests` 後直接重新處理一次。本地請求不會被刪除，因為 Firestore 上沒有這份文件。
- 每次 `RoomState` 更新，若自己是房主，把還沒處理過的房間請求**依 `createdAt` 由舊到新、一筆處理完才處理下一筆**（`createdAt` 還沒寫入的排最後）。處理失敗的請求下次更新再處理。

| `body.action` | 誰送 | 房主怎麼處理 |
|---|---|---|
| `join`（含 `name`, `avatarNumber`, `game`） | 配對 | transaction 裡用 `admitJoin`（`matchmaking.dart`）判斷，見下表；處理完刪除請求 |
| `leave` | 放棄加入 | transaction：從 `participants` 與 `seats` 移除送出者並刪請求；送出者不在名單或房間不存在時只刪請求 |
| `start_game` | 等待畫面的「開始」 | 房間還是 `open` → 改成 `playing`；刪除請求 |
| `alive` | `sendAlivePing` | 只刪除請求 |
| `end_room` | `endRoom` | 刪除房間文件，刪除請求，並停止處理本輪剩下的請求 |
| `game_action` | 遊戲控制器 | 這裡不處理，見 [回合制同步](turn-based-sync.md) |

**房主判斷加入**（`game` 是送出者想玩的遊戲，快速配對為 `null`）：
| 情況 | 結果 |
|---|---|
| 送出者已在名單裡 | 不改房間 |
| 房間不是 `open` | 拒絕 |
| `game` 為 `null`，或和房間的遊戲相同且房間不是快速房 | 人數 < `maxPlayers` → 加入；否則拒絕 |
| `game` 為 G、房間是快速房 | 人數 < G 的上限 → 加入，同時把房間改成 G 的指定房（`gameType`、`quickMatch: false`、`maxPlayers`）；否則拒絕 |
| 其他（遊戲不同的指定房） | 拒絕 |

- 加入後人數等於 `maxPlayers` → 同一個 transaction 把 `state` 改成 `playing`（人滿自動開打）。
- 拒絕不寫回應；送出者從等待中的列表看出被拒（那間不見了、滿了、或改成別的遊戲），再算一次「我該待哪間」。
- 加入和開始由同一個房主依序處理：先到的是開始，後到的加入就被拒；先到的是加入，那個人就在牌局裡。

### 等待畫面
- 還沒有房間時顯示轉圈與「離開」；有房間後顯示遊戲名、`game.matching_status`（目前人數）、「開始」、「離開」。
- **開始**：房裡只有自己 → `leaveMatching()` 後導到那款遊戲的遊戲桌、不帶房號（單機局）；遊戲是房間的 `gameType`，還沒有房間時用想玩的遊戲。房裡 2 人以上 → `requestStart()` 送 `start_game`。
- **離開**：`leaveMatching()` 後導回 `/`。`leaveMatching` 放棄還沒有結果的加入、對目前房間 `leaveRoom`、停止訂閱等待中的房間。
- 畫面銷毀時只 `dispose` 控制器，不離開房間（開打時要帶著房間進遊戲桌）。

### 離開房間（leaveRoom）
遊戲桌的離開按鈕呼叫遊戲控制器的 `leaveRoom` 後立刻導回 `/`（`big_two_board_widget.dart`、`poker_99_board_widget.dart`、`sevens_board_widget.dart`）。

遊戲控制器的 `leaveRoom` 先停止監聽這個房間（`setRoomId(null)`，`gameStateStream` 變 `null`），再做下面的處理；之後不會再收到這個房間的更新。停止監聽是同步的，所以畫面不等 `leaveRoom` 完成就銷毀控制器也不會出錯。

`leaveRoom(roomId)` 在一個 transaction 裡：
- 房間不存在或自己不在名單裡 → 不做事。
- 只剩自己 → 刪除房間。
- 還有其他人 → 把自己移出 `participants` 與 `seats`；自己是房主時同時把房主交給剩下的第一個人。
- 不送 `leave` 請求給房主：房主換人後，寄給舊房主的請求沒有人會處理（requests 只讀 `managerUid == 自己`）。放棄加入是例外，見「配對：我該待哪間」，因為它必須排在加入請求之後處理。
- 失敗時由遊戲控制器顯示錯誤（見 [錯誤訊息](error-messages.md)）。

### 結束房間（endRoom）
遊戲結束畫面上的按鈕呼叫 `endRoom` 後導回 `/`。`endRoom`：
- 房間裡只有自己 → 直接刪除房間。
- 還有其他人 → 送 `end_room` 請求，房主收到後刪除整個房間。任何參與者都能觸發，不檢查身分。
- 刪除房間只刪房間文件，不刪 `requests`、`responses` 子集合。

### 房間存活與房主
- **房主維護**：只看自己目前的房間（`setRoomId` 的那間）。自己是房主時，`updatedAt` 距今超過 30 秒就刪除房間；超過 15 秒就寫一次空更新刷新 `updatedAt`。在房間有變動時與每 5 秒各執行一次。
- **接管房主**：非房主收到房間更新時，若 `updatedAt` 距今超過 30 秒且房內至少 2 人，依「除房主外的 participants 順序」計算順位 n，等到距 `updatedAt` 超過 `30 秒 + 3 秒 × n` 時，用 transaction 確認房主沒變就把自己設成房主。

### 未使用的舊實作
- `FirestoreRoomController`：操作 `rooms` 集合與 `participants` 子集合（`Participant` 實體）；沒有任何地方建立它。
- `FirestoreController`：把舊的 `BoardState` 兩個出牌區同步到 `matches/match_1/areas/*`；只在 `play_session_screen.dart:15` 被 import，從未建立。
- `lib/demo/`：井字棋與房間 demo，沒有路由能到達；只為了編譯而跟著新的介面調整。

## 已知問題
- 接管房主只在非房主收到房間更新時判斷。房主斷線後沒有人再寫房間文件，非房主就收不到更新，接管不會發生；房間也因為沒有房主維護而不會被刪除（配對把它當成不活躍而略過）。
- `sendAlivePing` 與 `requestToJoinRoom` 沒有呼叫端。
- 房間刪除後 `requests`、`responses` 子集合留在 Firestore；配對時的搬家會讓殘留的請求文件變多。
- 加入請求送出後如果 app 被關掉，房主之後仍可能核准，那個人會留在名單裡直到房間被刪或被離開。
