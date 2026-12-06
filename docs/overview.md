# 專案概覽

用 Flutter 開發的多人撲克遊戲平台，目前包含「大老二 (Big Two)」、「Poker 99」、「接龍 (Sevens)」與「21點 (Blackjack)」四款遊戲。以 Firebase Firestore 同步多人對局，也可以和電腦玩家單機對戰。

## 功能與畫面

| 畫面/功能 | 路由 | 用途 | 對應檔案 |
|---|---|---|---|
| 主選單 | `/` | 進入點：快速配對、選擇遊戲、進入設定 | `lib/main_menu/main_menu_screen.dart` |
| 等待畫面 | `/match?game=` | 所有遊戲與快速配對共用：自動找房／開房、人數、開始、離開；開打後導到遊戲桌 | `lib/play_session/matching_screen.dart` |
| 大老二對局 | `/play?room=` | 大老二遊戲桌面：發牌、出牌、玩家互動 | `lib/play_session/play_session_screen.dart` |
| 結算畫面 | `/play/won` | 遊戲結束後顯示勝負與分數 | `lib/win_game/win_game_screen.dart` |
| Poker 99 對局 | `/poker99?room=` | Poker 99 遊戲桌面：點數加總與功能牌 | `lib/play_session/poker_99_play_session_screen.dart` |
| 接龍對局 | `/sevens?room=` | 接龍遊戲桌面：四列接龍、出牌與蓋牌、結算 | `lib/play_session/sevens_play_session_screen.dart` |
| 21點對局 | `/blackjack?room=` | 21點遊戲桌面：同時要牌／停牌、回合結果、5 回合總分結算 | `lib/play_session/blackjack_play_session_screen.dart` |
| 系統設定 | `/settings` | 音效、音樂、暱稱、頭像、牌面主題、語言等 | `lib/settings/settings_screen.dart` |

路由定義在 `lib/router.dart`。遊戲桌帶 `?room=` 時進那間線上房，沒帶時開單機局。

## 架構

依賴方向為 **UI → Controller (Provider) → Entity / Game Internals**。

### 邊界圖

```text
+-------------------------------------------------------------------------+
| 展示層 (Presentation)                                                    |
|   main_menu/   play_session/（含共用的等待畫面）  win_game/  settings/   |
|   widgets/                                                              |
|   debug_connection/（debug build 的連線除錯視窗，讀控制層的快照串流）  |
|   settings/ 的「複製紀錄」讀 firestore_log/                              |
+-----------------------------------+-------------------------------------+
                                    | 透過 Provider 取得 Controller
+-----------------------------------v-------------------------------------+
| 控制層 (Control)                                     multiplayer/        |
|   房間：FirestoreRoomStateController（共用 rooms 集合、配對、房主請求） |
|         matchmaking（我該待哪間、房主判斷加入；純 Dart）                 |
|   對局：FirestoreBigTwoController / FirestorePoker99Controller /        |
|         FirestoreSevensController / FirestoreBlackjackController        |
|         └ 透過 GamePlayStrategy 切換：                                   |
|             線上 → FirestoreTurnBasedGameController (Firestore)          |
|             單機 → BotContext (本地)                                     |
|   電腦玩家：big_two_ai/、poker_99_ai/、sevens_ai/、blackjack_ai/         |
+-----------------------------------+-------------------------------------+
                                    |
+-----------------------------------v-------------------------------------+
| 核心數據與規則層 (Core & Data)                                           |
|   entities/        Room、GameType、Participant、BigTwoState、Poker99State、|
|                    SevensState、BlackjackState（JSON）                  |
|   game_internals/  牌組、牌型、BigTwoDelegate、Poker99Delegate、        |
|                    SevensDelegate、BlackjackDelegate（純 Dart）         |
+-------------------------------------------------------------------------+
firestore_log/（支援模組）：FirestoreLog 訂閱 Logger('firestore')，保留最近 1000 筆（收到的快照、送出的請求）
  控制層只寫 package:logging，不依賴 FirestoreLog；設定畫面讀它來複製
外部：Firebase Firestore（狀態同步）、Firebase Auth、shared_preferences（設定）
```

- `game_internals/` 不依賴 Firebase 或 Flutter UI，只放純粹的遊戲規則。
- `entities/` 只負責資料結構與 JSON 轉換。
- UI 不直接操作 Firestore，一律經過 Controller。
- Firestore 與 Auth 由 `lib/main.dart` 選定後以 Provider 提供；`flutter run --dart-define=FIREBASE=fake` 改用 `FakeFirebaseFirestore` 與已登入的 `MockFirebaseAuth`，不連 Firebase。

## 資料流

```text
UI 操作 → Controller 寫入 Firestore（或單機模式寫入 BotContext）
        → Controller 監聽狀態更新 → UI 重新渲染
```

各環節的細節見下方 spec。

## 技術棧

Flutter (Mobile/Web)、Provider、Firebase Firestore & Auth、Go Router、Easy Localization（zh / en / ja）、Audioplayers、QR Flutter。

## 文件索引

| 文件 | 說明 |
|---|---|
| [specs/room.md](specs/room.md) | 共用 rooms 集合、等待畫面、配對與搬家規則、房間請求、離開房間 |
| [adr/adr_001-shared-rooms-with-rank-merge.md](adr/adr_001-shared-rooms-with-rank-merge.md) | 三款遊戲共用一個 rooms 集合，同時開房用排序規則合併 |
| [specs/turn-based-sync.md](specs/turn-based-sync.md) | 回合制遊戲在 Firestore 上的狀態同步通用機制 |
| [specs/bot-mode.md](specs/bot-mode.md) | 單機（電腦玩家）模式與線上模式 |
| [specs/messages.md](specs/messages.md) | 房間訊息 |
| [specs/big-two-rules.md](specs/big-two-rules.md) | 大老二規則：牌型、比較、回合、勝負 |
| [specs/big-two-ai.md](specs/big-two-ai.md) | 大老二電腦玩家的出牌策略 |
| [specs/big-two-board.md](specs/big-two-board.md) | 大老二對局畫面與共用的牌、頭像元件 |
| [specs/poker-99-rules.md](specs/poker-99-rules.md) | Poker 99 規則、功能牌與電腦玩家策略 |
| [specs/poker-99-board.md](specs/poker-99-board.md) | Poker 99 對局畫面 |
| [specs/sevens-rules.md](specs/sevens-rules.md) | 接龍規則：能出的牌、出牌／蓋牌、回合、計分與名次 |
| [specs/sevens-ai.md](specs/sevens-ai.md) | 接龍電腦玩家的出牌與蓋牌策略 |
| [specs/sevens-board.md](specs/sevens-board.md) | 接龍對局畫面 |
| [specs/blackjack-rules.md](specs/blackjack-rules.md) | 21點規則：點數、同時決定要牌／停牌、回合得分、5 回合名次、電腦玩家 |
| [specs/blackjack-board.md](specs/blackjack-board.md) | 21點對局畫面 |
| [specs/result-panel.md](specs/result-panel.md) | 所有遊戲共用的結算面板：名次、自己優先、已離開的人 |
| [specs/settings.md](specs/settings.md) | 設定、個人化、多國語言、License |
| [specs/error-messages.md](specs/error-messages.md) | 錯誤訊息的顯示 |
| [specs/debug-connection.md](specs/debug-connection.md) | debug build 的連線除錯視窗：Firestore 完整狀態與變動標示 |
| [specs/firestore-log.md](specs/firestore-log.md) | 連線紀錄：收到的 Firestore 內容（匯出成差異）、自己送出的請求與時間，設定畫面可複製 |
| [UI設計原則.md](UI設計原則.md) | 美術設計原則：色彩、對比度與無障礙、間距、排版 |
| [specs/design-system.md](specs/design-system.md) | 顏色角色、主要/次要按鈕、字級、間距與已套用的畫面 |
