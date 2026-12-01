# 房間訊息

用 Firestore 收送房間內訊息（例如系統通知）的資料結構與控制器。目前沒有任何畫面或遊戲控制器使用它，使用者看不到這個功能。

## 相關檔案
- `lib/entities/message.dart` — `Message` 實體與 JSON 轉換。
- `lib/multiplayer/firestore_message_controller.dart` — 訂閱與送出某個房間的訊息。

## 行為

### Message 欄位
| 欄位 | 型別 | 說明 |
|---|---|---|
| `id` | `String` | 建構時沒給就產生 UUID v4（`message.dart:37`） |
| `systemText` | `String?` | 訊息文字（系統訊息） |
| `uid` | `String` | 送出者 uid |
| `targetUid` | `String?` | 指定接收者；沒有任何程式依它過濾 |
| `displayName` | `String` | 送出者顯示名稱 |
| `createdAt` | `DateTime?` | Firestore 的 `Timestamp` 與 `DateTime` 互轉（`message.dart:8-12`） |
| `roomId` | `String` | 所屬房間 |

- `Message.empty`：所有必填字串都為空的預設值。

### Firestore 路徑
- 訊息存在 `matches/{roomId}/messages/{自動 id}`（`firestore_message_controller.dart:38-45`），不在遊戲房間集合（`big_two_rooms`、`poker_99_rooms`，見 [房間](room.md)）底下。

### 接收
- 控制器建立時就訂閱 `messages`，依 `createdAt` 由舊到新排序；每次快照把完整列表推到 broadcast 串流 `messages`（`:48-59`）。
- 監聽發生錯誤 → 記 log，並把錯誤轉送到 `messages` 串流。
- broadcast 串流不保留最新值，晚訂閱的人要等下一次快照才收得到。

### 送出
- `sendMessage(message)` 用 `add()` 新增文件，並把 `createdAt` 換成 server timestamp（`:66-89`）。
- 送出失敗 → 只記 log，不往外丟，呼叫端不知道失敗。
- 本機寫入後、伺服器時間回來前，快照裡的 `createdAt` 是 `null`。

### 釋放
- `dispose()` 取消 Firestore 訂閱並關閉串流。

## 已知問題
- 沒有使用端：`lib/` 裡的畫面與控制器都沒有建立 `FirestoreMessageController` 或 `Message`。
- 路徑用 `matches/{roomId}`（`firestore_message_controller.dart:39`、`:80`），與目前的房間集合不同。房間刪除時訊息也不會一起刪除。
- 文件 id 由 `add()` 自動產生，和文件內的 `id` 欄位不同（`:79-83`）。
- 只有 `systemText`，沒有一般聊天內容的欄位；`targetUid` 沒有作用。
