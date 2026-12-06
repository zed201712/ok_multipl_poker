# 設定與玩家個人化

玩家在設定畫面調整頭像、暱稱、語言、牌面主題、音效與音樂，並可開啟 License 頁面；首次啟動時主選單會強制彈出 onboarding 讓玩家先設定頭像與暱稱。所有設定存在本機，跨次啟動保留。

## 相關檔案
- `lib/settings/settings.dart` — `SettingsController`：以 `ValueNotifier` 保存所有設定值，負責載入、寫回持久化、頭像索引換算、語言切換。
- `lib/settings/persistence/settings_persistence.dart` — 設定持久化介面。
- `lib/settings/persistence/local_storage_settings_persistence.dart` — 正式實作，使用 `shared_preferences`（iOS NSUserDefaults／Android SharedPreferences／Web local storage）。
- `lib/settings/persistence/memory_settings_persistence.dart` — 記憶體實作，供測試注入。
- `lib/settings/settings_screen.dart` — 設定畫面（路由 `/settings`）。
- `lib/settings/avatar_selection_screen.dart` — 頭像選擇畫面。
- `lib/settings/custom_name_dialog.dart` — 修改暱稱的對話框。
- `lib/settings/onboarding_sheet.dart` — 首次啟動的引導 bottom sheet。
- `lib/style/card_theme_manager/big_two_card_theme.dart` — `BigTwoCardTheme` enum：可選的牌面主題與循環切換。
- `lib/style/card_theme_manager/card_theme_manager.dart` — 主題介面：頭像列表、主選單背景、對局背景、卡背、預覽圖、牌面圖路徑。
- `lib/style/card_theme_manager/weave_zoo_card_theme_manager.dart`、`goblin_card_theme_manager.dart` — 兩個主題的資源路徑與頭像清單。
- `lib/style/card_theme_manager/avatar_entity.dart` — 頭像資料（圖片路徑、說明文字）。
- `lib/player_progress/**` — 模板遺留的「最高關卡」進度，見下方「玩家進度」。
- `lib/main.dart` — 註冊 `EasyLocalization` 與 `SettingsController`、`AudioController` 等 Provider。
- `lib/main_menu/main_menu_screen.dart` — 套用已儲存語言、觸發 onboarding、總音訊開關按鈕。
- `lib/audio/audio_controller.dart` — 依設定值開關音樂與音效。

## 行為

### 設定值與持久化
`SettingsController` 在建構時非同步載入全部設定，完成後 `initializationFinished` resolve。每個 setter 先更新 `ValueNotifier`，再寫入持久化（不等待寫入完成）。

| 項目 | 預設值 | 持久化 key | 效果 |
|---|---|---|---|
| 總音訊 `audioOn` | `true`；**Web 每次啟動強制為 `false`**（忽略已存值） | `audioOn` (bool) | 關閉時音樂與音效全部停止，不改動 `musicOn`／`soundsOn` |
| 音效 `soundsOn` | `true` | `soundsOn` (bool) | 關閉時停止正在播放的音效，之後 `playSfx` 不播放 |
| 音樂 `musicOn` | `true` | `musicOn` (bool) | 關閉時暫停音樂；開啟且 `audioOn` 為真時繼續或開始播放 |
| 暱稱 `playerName` | `'Player'` | `playerName` (String) | 進房時帶入玩家資料（見 [room.md](room.md)） |
| 頭像 `playerAvatarNumber` | `0`（全域索引） | `playerAvatarNumber` (int，存**主題內相對索引**) + `playerAvatarCardTheme` (String，主題名稱) | 進房時帶入；對局中顯示（見 [big-two-board.md](big-two-board.md)） |
| 牌面主題 `currentCardTheme` | `weaveZoo` | `cardTheme` (String，enum name) | 決定主選單背景、對局背景、卡背、牌面圖 |
| 語言 `currentLocale` | 系統語言；不支援時 `en` | `locale` (String，`Locale.toString()`，如 `zh`) | 切換 App 介面語言 |
| onboarding 完成 `hasCompletedOnboarding` | `false` | `hasCompletedOnboarding` (bool) | `false` 時主選單彈出 onboarding |
| 測試模式 `testModeOn` | `false` | 不持久化 | 沒有任何 UI 可開啟；為真時對局畫面顯示除錯工具（見 [error-messages.md](error-messages.md)） |

- 讀到的 `cardTheme` 不是現有 enum name 時 → 退回 `weaveZoo`（`settings.dart:209-215`）。

### 設定畫面（`/settings`）
由上到下：

| 項目 | 互動 | 結果 |
|---|---|---|
| 標題「settings」 | — | — |
| 圓形頭像 + 「tap_to_change_avatar」 | 點擊 | push 頭像選擇畫面 |
| Name 列，右側顯示 `‘暱稱’` | 點擊 | 開啟修改暱稱對話框 |
| Language 列：目前語言名稱 + 右箭頭 | 點右箭頭 | 依序循環 English → 繁體中文 → 日本語 → English |
| Theme 列：左箭頭、主題預覽圖（120×160）、右箭頭 | 點箭頭 | 切換到上一個／下一個主題（循環），立即儲存 |
| Sound 列（`graphic_eq`／`volume_off` 圖示） | 點擊 | 切換 `soundsOn` |
| Music 列（`music_note`／`music_off` 圖示） | 點擊 | 切換 `musicOn` |
| Copy log 列（`copy` 圖示） | 點擊 | 把連線紀錄（見 [firestore-log.md](firestore-log.md)）複製到剪貼簿，顯示 SnackBar「已複製 N 筆」；和 License 列一樣需要版本號，讀取完成前不顯示 |
| License 列 | 點擊 | 開啟 Flutter 內建 `showLicensePage`，App 名稱與版本號由 `package_info_plus` 從平台讀取（即 `pubspec.yaml` 的 `version`）；讀取完成前此列不顯示 |
| QR Code 圖片 | — | 顯示固定圖檔 `assets/images/goblin_cards/goblin_qr.png`，不是動態產生 |
| Back 按鈕 | 點擊 | `GoRouter.pop()` 返回 |

- 整個畫面包在 `currentLocale` 的 `ValueListenableBuilder` 內，切換語言後立即重繪。
- 總音訊開關不在設定畫面，在主選單底部的喇叭圖示（`volume_up`／`volume_off`）。
- 大老二與 Poker 99 對局畫面的設定圖示（`assets/images/settings.png`）也會 push `/settings`。

### 暱稱
- 對話框：輸入框預填目前暱稱，最多 12 字元（強制截斷）；**每次輸入變更即時儲存**，按鍵盤 Done 或「Close」關閉。沒有取消，也不檢查空字串。
- onboarding 裡的暱稱輸入框同樣即時儲存，但沒有長度限制。

### 頭像
- 頭像清單 = 依 `BigTwoCardTheme.values` 順序串接各主題的頭像：`weaveZoo` 14 張（全域 0–13，`zoo_cards_000`–`013`），`goblin` 18 張（全域 14–31，`goblin_1_000`–`017`）。頭像清單與目前選的牌面主題無關，永遠列出全部。
- 選擇畫面：3 欄格狀；點擊只移動選取框（琥珀色）並更新下方說明文字，不會立即生效。綠色勾 → 儲存並返回；紅色 X → 不儲存返回。
- 說明文字：goblin 頭像 1–13 有各自說明，其餘 goblin 用預設說明「善良的哥布林…」；weaveZoo 頭像說明為空字串。
- 儲存格式：記憶體與 UI 使用全域索引；寫入時換算成（主題名稱, 主題內索引）分別存入 `playerAvatarCardTheme` 與 `playerAvatarNumber`，讓某個主題增減頭像時不影響其他主題的選擇。
- 載入：
  - 有 `playerAvatarCardTheme` → 用主題名稱 + 相對索引換回全域索引；主題不存在或結果越界 → `0`。
  - 沒有 `playerAvatarCardTheme`（舊資料）→ 把 `playerAvatarNumber` 當全域索引使用，並立即改寫成新格式。
- 全域索引越界時，`currentAvatarPath` 回傳第一張頭像。

### 牌面主題
- 可選主題：`weaveZoo`、`goblin`（enum 順序即切換順序）。
- 每個主題提供：主選單背景 `mainBackgroundImagePath`、對局背景 `gameBackgroundImagePath`、卡背 `cardBackImagePath`、設定頁預覽圖 `themePreviewImagePath`、`getCardImagePath(card)`（`card.value` 不在 0–13 時丟 `ArgumentError`）。
- 主選單監聽 `currentCardTheme`，切換後背景立即更換；對局中牌與卡背的顯示見 [big-two-board.md](big-two-board.md)。

### 首次啟動 onboarding
- 主選單每次 build 後檢查：`hasCompletedOnboarding == false` 且目前沒有正在顯示 → 彈出 bottom sheet（不可點外部關閉、不可拖曳、`PopScope(canPop: false)` 擋返回鍵）。
- 內容：「welcome」標題、圓形頭像（點擊 push 頭像選擇畫面）、「your_name」暱稱輸入框、「lets_play」按鈕。
- 按「lets_play」→ `hasCompletedOnboarding = true` 並關閉。只有這個按鈕能關閉 sheet。
- 檢查時機只看記憶體值；設定尚未載入完成時讀到的是預設 `false`，可能對已完成的玩家短暫彈出（見已知問題）。

### 多國語言
- 使用 `easy_localization`，翻譯檔在 `assets/translations/`：`en.json`、`zh.json`（繁體中文）、`ja.json`；`fallbackLocale` 為 `en`，`useOnlyLangCode: true`（只比對語言碼）。
- 語言來源以 `SettingsController` 的 `locale` key 為準：
  - 未存過（讀到 `'none'`）→ 取系統語言；語言碼不在 en/zh/ja → `en`。
  - 主選單與 onboarding 在 `initializationFinished` 後呼叫 `setLanguage` 套用到 `context.setLocale`。
- `setLanguage` 對不支援的語言碼回傳 `false` 且不做任何事；成功則更新 `currentLocale`、`context.setLocale`、儲存。
- 循環切換以 `context.locale`（實際顯示中的語言）為起點，找不到時從 English 開始。
- 語言名稱固定顯示為 English／繁體中文／日本語，不翻譯。

### 音訊開關行為
- `AudioController` 透過 `ProxyProvider2` 綁定 `SettingsController`，監聽 `audioOn`、`musicOn`、`soundsOn`。
- 綁定當下 `audioOn && musicOn` → 非 Web 立即播放背景音樂；Web 不自動播放（需使用者互動）。
- `audioOn` 轉真 → 若 `musicOn` 則繼續／開始音樂；轉假 → 暫停音樂並停止所有音效。
- App 進入 paused／hidden／detached → 停止所有聲音；resumed 且 `audioOn && musicOn` → 繼續音樂。
- `playSfx` 在 `audioOn` 或 `soundsOn` 為假時直接忽略。

### 玩家進度
- `PlayerProgress` 在 `main.dart` 註冊為 `ChangeNotifierProvider`，持久化 key `highestLevelReached` (int，預設 0)。
- 目前沒有任何畫面或邏輯讀寫它；屬於 Flutter 遊戲模板的遺留。

## 已知問題
- `local_storage_settings_persistence.dart:51,55` — `cardTheme` 的預設字串是不存在的 `'weaveDreamMiniature'`，靠 `settings.dart:212` 的 `orElse` 退回 `weaveZoo` 才正常。
- `settings.dart:103` — `setCardTheme` 檢查頭像是否超出「新主題」範圍，但 `avatarList` 是所有主題的合集，條件實際上不會成立。
- `settings.dart:34` — `testModeOn` 沒有任何 UI 或持久化可以開啟，對局的除錯工具實際上無法使用。
- `main_menu_screen.dart:45` — onboarding 檢查沒有等待 `initializationFinished`，設定載入前的第一幀讀到預設 `false`，已完成 onboarding 的玩家可能看到 sheet 彈出。
- `onboarding_sheet.dart:108` — onboarding 的暱稱輸入沒有 12 字元上限，與 `custom_name_dialog.dart:44` 不一致；兩處都允許空字串。
- 未翻譯的硬編碼字串：`settings_screen.dart:87`（`'Name'`）、`custom_name_dialog.dart:39,59`（`'Change name'`、`'Close'`）、`avatar_selection_screen.dart:34`（`'Select Avatar'`）、`main_menu_screen.dart:87`（`'Welcome!'`）。
- `weave_zoo_card_theme_manager.dart:34` — TODO：weaveZoo 頭像沒有說明文字。
- `settings_screen.dart:12,15` — 匯入了 `qr_flutter` 與 `player_progress` 但沒有使用。
- `main.dart:88` — `PlayerProgress` 已註冊但無人使用；翻譯檔仍留有 `reset_progress`、`progress_reset_message` 兩個無人使用的 key。
