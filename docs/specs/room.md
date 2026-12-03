# 房間

玩家從主選單選一款遊戲後，在遊戲桌按「配對」加入或建立一個 Firestore 上的公開房間；房間記錄參與者與房主（manager），所有對房間的變更都由房主處理其他人送來的請求。

## 相關檔案
- `lib/main_menu/main_menu_screen.dart` — 主選單，選大老二或 99 後導到對應路由。
- `lib/router.dart` — `/play`（大老二）、`/poker99`（99）、`/settings` 路由。
- `lib/multiplayer/firestore_room_state_controller.dart` — 房間的建立、配對、離開、結束、房主維護，以及請求／回應的讀寫與處理。
- `lib/entities/room.dart`、`participant_info.dart` — 房間文件與參與者資料。
- `lib/entities/room_request.dart`、`room_response.dart`、`room_state.dart` — 請求、回應、與「房間＋請求＋回應」的組合狀態。
- `lib/multiplayer/firestore_room_controller.dart`、`firestore_controller.dart`、`lib/entities/participant.dart` — 舊實作，目前沒有任何地方建立或呼叫（見「未使用的舊實作」）。

## 行為

### 進入點
- 主選單按「大老二」→ `go('/play')`；按「99」→ `go('/poker99')`（`main_menu_screen.dart:103`、`:111`）。
- 兩個畫面各自建立一個遊戲控制器，遊戲控制器內部建立一個 `FirestoreRoomStateController`，綁定一個集合：大老二用 `big_two_rooms`，99 用 `poker_99_rooms`（`firestore_big_two_controller.dart:46`、`firestore_poker_99_controller.dart:46`）。兩款遊戲的房間互不相通。
- 使用者身分是 Firebase 匿名登入的 uid。App 啟動時先登入（`main.dart:52`）；控制器建立時若沒有登入使用者會再登入一次（`firestore_room_state_controller.dart:61-65`）。

### Firestore 結構
房間文件 `{collection}/{roomId}`，由 `createRoom` 寫入（`firestore_room_state_controller.dart:156-176`）：

| 欄位 | 內容 |
|---|---|
| `creatorUid`, `managerUid` | 建立者 uid；建立時房主就是建立者 |
| `title`, `matchMode`, `visibility` | 線上配對固定為 `'Turn Based Game'`、`'turn_based'`、`'public'`（`firestore_turn_based_game_controller.dart:207-213`） |
| `maxPlayers` | 線上配對由遊戲決定：大老二 4、Poker 99 6（各遊戲控制器建立 `OnlineMultiplayerStrategy` 時傳入）；遊戲中會被改成實際人數，見 [回合制同步](turn-based-sync.md) |
| `state` | 建立時 `'open'`，之後沒有任何程式修改它 |
| `body` | 遊戲狀態 JSON 字串，建立時為空；格式見 [回合制同步](turn-based-sync.md) |
| `randomizeSeats` | 線上配對為 `true`，由遊戲 delegate 在開局時決定是否洗座位 |
| `participants` | `[{id, name, avatarNumber}]`，name 與 avatarNumber 取自 [設定](settings.md) |
| `seats` | `[uid]`，與 participants 同步增減；讀取時不使用，`Room.seats` 是由 `participants` 算出來的（`room.dart:32`） |
| `createdAt`, `updatedAt` | server timestamp；每次 `updateRoom` 都會刷新 `updatedAt` |

子集合：
- `{collection}/{roomId}/requests/{id}`：`requestId, roomId, participantId, managerUid, body, createdAt`（`:556-564`）。
- `{collection}/{roomId}/responses/{id}`：`requestId, responseId, roomId, participantId, body, createdAt`（`:609-617`）。

### 訂閱
- 控制器建立後訂閱整個集合（`roomsStream`），並每 5 秒執行一次房主維護（`:49-59`、`:109-119`）。
- `setRoomId(roomId)` 把房間文件、requests、responses 三個串流合成 `RoomState` 推到 `roomStateStream`（`:67-88`）：
  - requests 只讀 `managerUid == 自己` 的文件，依 `createdAt` 由新到舊（`:476-487`）。
  - responses 只讀 `participantId == 自己` 的文件（`:489-500`）。
  - 房間文件不存在時 `room` 為 `null`。
  - `roomId` 為空時推 `null`；未登入時丟例外。

### 配對（matchRoom）
使用者在遊戲桌按「配對」→ 遊戲控制器 → `matchRoom`（`:194-248`）。查詢 `state == 'open'` 且 `visibility == 'public'` 的房間，「活躍」指 `updatedAt` 距今 ≤ 30 秒（`updatedAt` 尚未寫入的也算活躍）：

```
自己在某個活躍房間的 participants 裡？ ──是──> 回到該房間（setRoomId）
        │否
有活躍且 participants < maxPlayers 的房間？ ──是──> 對第一個這種房間送 join 請求，並 setRoomId
        │否
建立新房間（自己是建立者與房主），setRoomId
```
- 送出 join 後不等待核准就訂閱房間；核准結果反映在房間文件的 `participants`。

### 房間請求
任何參與者呼叫 `sendRequest(roomId, body)`；`managerUid` 沒給時用目前 `RoomState` 裡的房主（`:510-566`）。兩者都沒有就丟例外 `targetManagerUid isEmpty.`。

- **房主自己送的請求不寫 Firestore**：若自己是目前房間的房主，產生一個 `isLocal: true`、id 為 `localRequest_<uuid>` 的請求，插到目前 `RoomState.requests` 最前面後直接重新處理一次（`:534-554`）。本地請求不會被刪除，因為 Firestore 上沒有這份文件。
- 每次 `RoomState` 更新，若自己是房主，依序處理所有請求（`:329-348`）：

| `body.action` | 誰送 | 房主怎麼處理 |
|---|---|---|
| `join`（含 `name`, `avatarNumber`） | `matchRoom`、`requestToJoinRoom` | transaction（`:350-391`）：已在房內 → 只刪請求；人數已滿 → 寫一筆 response `{status: denied, reason: room_full}` 並刪請求；否則把參與者加進 `participants` 與 `seats` 並刪請求 |
| `leave` | `leaveRoom` | transaction（`:393-419`）：從 `participants` 與 `seats` 移除送出者並刪請求；房間不存在時只刪請求 |
| `alive` | `sendAlivePing` | 只刪除請求 |
| `end_room` | `endRoom` | 刪除房間文件，刪除請求，並停止處理本輪剩下的請求 |
| `start_game`, `game_action` | 遊戲控制器 | 這裡不處理，見 [回合制同步](turn-based-sync.md) |

### 離開房間（leaveRoom）
畫面上的離開按鈕呼叫 `leaveRoom` 後立刻導回 `/`（`big_two_board_widget.dart:480-489`、`poker_99_board_widget.dart:518-527`）。

遊戲控制器的 `leaveRoom` 先停止監聽這個房間（`setRoomId(null)`，`gameStateStream` 變 `null`），再做下面的處理；之後不會再收到這個房間的更新。停止監聽是同步的，所以畫面不等 `leaveRoom` 完成就銷毀控制器也不會出錯。

`leaveRoom`（`firestore_room_state_controller.dart:250-270`）：
- 房間不存在 → 不做事。
- 自己是房主且還有其他人 → `handoverRoomManager` 在同一個 transaction 裡把房主交給 `participants` 中第一個不是自己的人，並把自己移出 `participants` 與 `seats`（`:290-325`）；不送 `leave` 請求，因為自己已停止監聽，沒有人會處理寄給自己的請求。
- 自己是房主且只剩自己 → 直接刪除房間。
- 不是房主 → 送 `leave` 請求給房主。
- 失敗時由遊戲控制器顯示錯誤（見 [錯誤訊息](error-messages.md)）。

### 結束房間（endRoom）
遊戲結束畫面上的按鈕呼叫 `endRoom` 後導回 `/`（`big_two_board_widget.dart:388`、`:491-500`；`poker_99_board_widget.dart:469`、`:529-538`）。`endRoom`（`firestore_room_state_controller.dart:272-288`）：
- 房間裡只有自己 → 直接刪除房間。
- 還有其他人 → 送 `end_room` 請求，房主收到後刪除整個房間。任何參與者都能觸發，不檢查身分。
- 刪除房間只刪房間文件，不刪 `requests`、`responses` 子集合。

### 房間存活與房主
- **房主維護**（`:121-135`）：對集合中每個 `managerUid == 自己` 的房間，`updatedAt` 距今超過 30 秒就刪除房間；超過 15 秒就寫一次空更新刷新 `updatedAt`。在集合有變動時與每 5 秒各執行一次。
- **接管房主**（`:421-464`）：非房主收到房間更新時，若 `updatedAt` 距今超過 30 秒且房內至少 2 人，依「除房主外的 participants 順序」計算順位 n，等到距 `updatedAt` 超過 `30 秒 + 3 秒 × n` 時，用 transaction 確認房主沒變就把自己設成房主。

### 未使用的舊實作
- `FirestoreRoomController`：操作 `rooms` 集合與 `participants` 子集合（`Participant` 實體）；沒有任何地方建立它。
- `FirestoreController`：把舊的 `BoardState` 兩個出牌區同步到 `matches/match_1/areas/*`；只在 `play_session_screen.dart:15` 被 import，從未建立。

## 已知問題
- 拒絕加入的 response 寫入的 `participantId` 是房主自己（`firestore_room_state_controller.dart:605-614`），而 responses 只讀 `participantId == 自己`（`:494`），所以被拒的玩家收不到；目前也沒有任何地方讀取 `RoomState.responses`。被拒的玩家仍停留在已訂閱的房間畫面。
- `sendResponse` 在 transaction 的 callback 裡執行（`:366`），transaction 重試時可能重複寫入。
- 接管房主只在非房主收到房間更新時判斷（`:93-95`）。房主斷線後沒有人再寫房間文件，非房主就收不到更新，接管不會發生；房間也因為沒有房主維護而不會被刪除（`matchRoom` 會把它當成不活躍而略過）。
- `sendAlivePing`（`:584`）與 `requestToJoinRoom`（`:568`）沒有呼叫端。
- `_approveJoinRequest` 在請求沒帶 `avatarNumber` 時寫入字串 `'1'`（`:378`），而 `ParticipantInfo` 以數字解析（`participant_info.g.dart:13`），之後解析房間會失敗。目前的呼叫端都有帶數字，所以不會觸發。
- 房間刪除後 `requests`、`responses` 子集合留在 Firestore（`:190-192`）。
- 開局後到第一個動作之前，`maxPlayers` 還是 6，房間仍可被配對加入（見 [回合制同步](turn-based-sync.md) 的已知問題）。
