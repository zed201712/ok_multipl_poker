# Design System

全 App 共用的顏色、按鈕、字級與間距。設計原則與對比度門檻見 [UI設計原則.md](../UI設計原則.md)。

**定義寫在 [`lib/style/design_system.dart`](../../lib/style/design_system.dart) 的 `DesignSystem`**：所有顏色、字級、間距的值只寫在那裡，本文件不重複，只寫怎麼使用與為什麼。

## 相關檔案
- `lib/style/design_system.dart` — `DesignSystem`：決定的值（種子色、釘住的顏色、字級、間距）
- `lib/style/app_theme.dart` — `buildAppTheme()`：把 `DesignSystem` 轉成 Flutter 的 `ThemeData`；`GameTableColors`：牌桌色的 ThemeExtension
- `lib/widgets/game_table.dart` — 對局的實心牌桌
- `lib/style/my_button.dart` — 主要按鈕與次要按鈕
- `lib/style/palette.dart` — 各畫面背景色（沿用）
- `lib/widgets/rounded_label.dart` — 標題標籤

## 怎麼取值

```text
DesignSystem ──► buildAppTheme() ──► MaterialApp(theme:) ──► Theme.of(context) ──► 元件
                                                                      （間距除外）
```

- 只有 `buildAppTheme()` 讀 `DesignSystem` 的顏色與字級。元件一律用 `Theme.of(context)` 取值，不直接讀 `DesignSystem`。這樣 Flutter 內建元件（Dialog、TextField、Chip）會自動套用，測試也能注入同一個 theme。
- 間距直接用 `DesignSystem` 的常數。Flutter 的 Theme 沒有間距欄位，而且間距不會隨主題改變。
- 背景色沿用 `Palette`：sheet 與 dialog 用 `backgroundSettings`。

## 色彩
- `ColorScheme` 由種子色經 `ColorScheme.fromSeed`（Material 3 tonalSpot）產生；決定過的角色（主色、主色・淺）再用 `DesignSystem` 的值釘住。Flutter 升級改到產生演算法時，這些顏色不會跟著變。
- 中性色沿用種子色的色相（藍），彩度很低（[UI設計原則.md](../UI設計原則.md) 原則 2）。
- 牌面花色的紅色（`Palette.redPen`）屬於牌的圖案，不是 UI 角色。

| 用途 | ColorScheme 角色 |
|---|---|
| 主要按鈕 | `primary` / `onPrimary` |
| 次要按鈕 | `primaryContainer` / `onPrimaryContainer` |
| 輸入框標籤、標題標籤文字 | `onSurface` |
| 輸入框框線 | `onSurfaceVariant` |
| 標題標籤底色 | `surfaceContainerHighest` |
| 對局牌桌 | `GameTableColors.table` / `onTable`（ThemeExtension，不是 ColorScheme 的角色） |
| 牌桌上的主要按鈕 | `buildTableTheme()` 的 `primary` / `onPrimary`（= `tablePrimary` / `tableOnPrimary`） |
| 對局的座位（對手座位） | `GameTableColors.table` 底、`onTable` 字與圖示 |
| 目前出牌的玩家（頭像外框、名稱、「出牌中」、「輪到你」標籤底） | `GameTableColors.currentTurn`；標籤的字 `onCurrentTurn` |
| 下一位出牌的玩家（Poker 99 的名稱、「下個出牌」標籤底） | `GameTableColors.nextTurn`；標籤的字 `onNextTurn` |
| 牌桌上的警告文字（接龍確認蓋牌時的「罰 N 分」） | `buildTableTheme()` 的 `error`（Material 3 深色配色產生，不另加顏色） |

### 牌桌
- 對局畫面在背景插圖上鋪一張實心、沒有紋理的牌桌，牌都放在牌桌上。背景插圖與牌面插圖是同一種畫風，牌直接放在插圖上會和背景混在一起（圖地關係），遮罩只能調暗、去不掉紋理（[NN/g — Text Over Images](https://www.nngroup.com/articles/text-over-images/)；[UI設計原則.md](../UI設計原則.md) 原則 5、6）。
- 所有牌組主題共用同一個牌桌色。顏色帶種子色的色相（藍），彩度低（原則 2）。
- 牌桌上的文字（出牌的人、棄牌堆）用 `onTable`，一般文字至少 7:1；白色牌面與牌桌的對比至少 3:1（非文字元件，原則 3）。
- 牌桌上的按鈕用同一個種子色產生的深色配色（`buildTableTheme()`，元件用 `GameTableTheme` 包起來），釘住 `tablePrimary`／`tableOnPrimary`／`tableOnSurface`。原因：app 的配色是給淺色底的，放在深色牌桌上，主要按鈕和牌桌不到 3:1，停用按鈕（`onSurface` 38%）只有約 1.1:1，幾乎看不見；Material 3 在深色底上本來就改用淺色版的角色。
  - 主要按鈕：`tablePrimary` 底、`tableOnPrimary` 字。底色與牌桌至少 3:1（非文字元件），字與底色至少 4.5:1（大字）。
  - 停用：Material 3 預設樣式（`tableOnSurface` 12% 底、38% 字）。停用元件不要求對比度，但字與牌桌至少 2.5:1，讓玩家看得出按鈕在那裡。
- 對局畫面上牌桌外的座位與輪次標籤，底色一律實心（座位用 `table`，標籤用 `currentTurn`／`nextTurn`），不用半透明遮罩：放在插圖上的文字對比度會隨插圖變，沒辦法保證（同上，圖地關係）。
- 輪次顏色（`currentTurn`、`nextTurn`）在牌桌上至少 7:1（名稱是一般文字），配字色（`onCurrentTurn`、`onNextTurn`）與底色至少 7:1。`nextTurn`／`onNextTurn` 沿用 `tablePrimary`／`tableOnPrimary`，不另加輔助色（原則 1：輔助色越少越好）。

## 按鈕

| 種類 | 元件 | 用在 |
|---|---|---|
| 主要 | `MyButton` | 一個畫面最主要的動作：主選單的遊戲與設定、Onboarding 的「開始玩吧!」、對局的出牌操作、主選單的「快速配對」、等待畫面的「開始」、結算的「重新開始」 |
| 次要 | `MyButton.secondary` | 其餘動作：棄牌堆 dialog 的「關閉」、開局前與結算的「離開」 |

兩種共用：
- 圓角膠囊形，字用 `DesignSystem.button`（20 粗體，算大字，對比度 4.5:1 即達 AAA）。字級不得低於 18.5。
- 滑鼠移上時左右搖晃。
- 停用時用 Material 3 預設的停用樣式。
- 可點範圍至少 48×48。

### 尚未套用
下列檔案的按鈕仍是 Flutter 預設的 `ElevatedButton`／`TextButton`，字維持改版前的 `titleSmall`（14）。除了這些檔案與 `MyButton` 本身，`lib/` 不得直接使用 `ElevatedButton`、`TextButton`、`FilledButton`、`OutlinedButton`（`test/unit/button_usage_test.dart` 依本清單檢查；圖示按鈕 `IconButton` 不在此限）。套用後從清單移除。

- `lib/settings/avatar_selection_screen.dart`
- `lib/settings/custom_name_dialog.dart`
- `lib/widgets/error_overlay_widget.dart`
- `lib/play_session/debug_text_widget.dart`

## 字級
5 級，對應到 `TextTheme`：display → `displaySmall`、title → `headlineSmall`、button → `labelLarge`、body → `bodyLarge`、caption → `bodySmall`。display 與 title 用 Permanent Marker；這個字體沒有中日文字，中日文標題會由系統字體顯示。

## 已套用的畫面

### Onboarding sheet（`lib/settings/onboarding_sheet.dart`）
- 背景 `Palette.backgroundSettings`，上方圓角 20，內距 32。
- 標題「歡迎!」用 title 級。
- 輸入框的標籤用 `onSurface`，框線用 `onSurfaceVariant`。
- 「開始玩吧!」是主要按鈕，寬度填滿。
- 元件間距：標題與頭像 32、頭像與提示 8、提示與輸入框 24、輸入框與按鈕 48、按鈕下方 24。

### 棄牌堆 dialog（`lib/play_session/discard_pile_dialog.dart`）
- 背景 `Palette.backgroundSettings`，圓角 16，內距 16。
- 內容是帶標籤的牌格，高 200；標籤預設「棄牌堆」（`game.discard_pile`），呼叫端可傳入其他標題。
- 「關閉」是次要按鈕，點擊關閉 dialog。

### 標題標籤（`RoundedLabel`，所有 `CardContainer` 的標題）
- 膠囊形，`surfaceContainerHighest` 底、`onSurface` 字，沒有框線。
- 字用 `titleSmall`（14），維持改版前的大小；Chip 預設的 `labelLarge` 是 button 級。
