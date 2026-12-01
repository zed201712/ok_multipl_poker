# UI 設計原則

本專案所有畫面與元件的美術設計原則。具體的色票、字級、元件規格寫在 design system 的 spec，本文件只寫原則。

## 查證後修正的地方

| 原則 | 原本的寫法 | 修正 | 依據 |
|---|---|---|---|
| 3 | 「字體小於 18 對比度 > 7:1，大於 18 > 4.5:1」 | WCAG 的 18 是 **18 pt ≈ 24 px**，不是 18 px；粗體的門檻是 **14 pt ≈ 18.5 px**。剛好等於門檻算大字（原文是「至少」） | WCAG 2.2 SC 1.4.6 |
| 3 | 對比度一律 AAA | W3C 不建議把 AAA 當作全面強制的政策。本專案把**文字**訂為 AAA，並列出例外 | WCAG 2.2 Understanding Conformance |
| 3 | 只講文字 | 補上：按鈕邊界、圖示等非文字元件至少 3:1；資訊不能只靠顏色傳達 | WCAG 2.2 SC 1.4.11、1.4.1 |
| 4 | 「由 2 跟 4 整除」 | 能被 4 整除就一定能被 2 整除，改成「4 的倍數」 | — |
| 2 | 加藍色增加高級感 | 「高級感」是美感判斷，沒有標準可查。可查到的做法是：中性色帶一點**主色的色相**，彩度很低（Flutter `ColorScheme.fromSeed` 預設的 tonalSpot：neutral 彩度 6、neutral variant 8）。本專案主色是藍色，所以就是加一點藍 | Material 3 色彩系統 |

其餘原則（1、5、6、7、8）查證後沒有錯誤，下面補上出處。

## 1. 色彩系統分四類

| 類別 | 用途 | 規則 |
|---|---|---|
| 主色 | 主要互動元件（主要按鈕）、品牌識別 | 一個色相，用深淺做出層次 |
| 中性色 | 文字、背景、框線、陰影、停用狀態 | 見原則 2 |
| 功能色 | 成功（綠）、警告（黃）、錯誤（紅）、資訊（藍） | 每個功能色都要有深、淺兩階：淺色當底，深色當文字或圖示 |
| 輔助色 | 需要和主色區分的次要強調 | 數量越少越好 |

- 每個底色都要定義搭配的文字色（Material 3 稱為 on-color，例如 `primary` 配 `onPrimary`），並符合原則 3 的對比度。
- 依據：Material 3 從一個種子色產生 primary、secondary、tertiary、neutral、neutral variant 五組色階，另有 error（[Android Developers — Color](https://developer.android.com/design/ui/mobile/guides/styles/color)）。

## 2. 善用中性色

- 文字、背景、框線、陰影優先用中性色，畫面才不會花。
- 中性色不用純灰：混入一點主色的色相，彩度很低，讓整體色調一致。
- 依據：Material 3 的 neutral 和 neutral variant 色階沿用種子色的色相，Flutter 預設（tonalSpot）的彩度分別是 6 和 8；本專案種子色 `#0050bc` 產生的中性色色相是 269（藍）（[material-color-utilities](https://github.com/material-foundation/material-color-utilities)）。

## 3. 易讀性與無障礙

### 對比度（目標 AAA）

| 文字 | 定義（Flutter 邏輯像素 ≈ CSS px） | 對比度至少 |
|---|---|---|
| 一般文字 | fontSize < 24，且不是「粗體且 ≥ 18.5」 | **7 : 1** |
| 大字 | fontSize ≥ 24，或粗體（w700）且 ≥ 18.5 | **4.5 : 1** |
| 非文字元件（按鈕邊界、圖示、焦點框） | — | 3 : 1（AA） |

例外（WCAG 本身也排除這些）：logo、圖片裡的文字（例如牌面插圖），以及停用中的元件。

### 無障礙
- **讀屏**：每個可以點的元件都要有語意標籤，TalkBack 和 VoiceOver 點到時要能唸出看得懂的描述。只有圖片的元件（牌、頭像、圖示按鈕）要用 `Semantics` 補上文字，例如「紅心 8」。
- **放大字體**：系統字體放大時，畫面要能讀，也要能操作。
- **點擊範圍**：至少 48×48，目標之間至少相隔 8。
- **不只靠顏色**：牌的花色、出牌合不合法等狀態，除了顏色還要有文字、形狀或圖示。
- **檢查方式**：widget 測試用 `meetsGuideline(textContrastGuideline)`、`androidTapTargetGuideline`、`labeledTapTargetGuideline`。

依據：[WCAG 2.2 SC 1.4.6](https://www.w3.org/WAI/WCAG22/Understanding/contrast-enhanced.html)、[SC 1.4.11](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)、[SC 1.4.1](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html)、[Conformance](https://www.w3.org/WAI/WCAG22/Understanding/conformance)、[Flutter — Accessibility](https://docs.flutter.dev/ui/accessibility)、[Material — Touch target size](https://support.google.com/accessibility/android/answer/7101858)。

## 4. 間距用 4 的倍數

- 常用刻度：**4、8、16、24、32、48、64**。
- 元件之間、版面的間距以 8 為單位；圖示、文字和元件內部的細部可以用 4。
- 依據：Material Design 的版面以 8dp 為格，小元素對齊 4dp（[Material — Spacing methods](https://material.io/design/layout/spacing-methods.html)）。

## 5. 善用留白

- 每個畫面只突顯當下要做的事；和這件事無關的東西移走，或降低它的存在感。
- 目標是不需要額外教學，使用者也看得懂、讀得順。
- 依據：Nielsen 第 8 條可用性原則「美感與極簡設計」：多出來的資訊會和必要的資訊搶注意力（[NN/g](https://www.nngroup.com/articles/aesthetic-minimalist-design/)）。

## 6. 用排版建立視覺關聯

- 同一組功能：間距較近、樣式相同（完形心理學的接近律、相似律）。
- 不同組：用較大的間距、底色或框把它們分開（共同區域律）。
- 分組本身就是引導，使用者看到分組就知道哪些東西是一起的。
- 依據：[Jakob Nielsen — Gestalt Principles for Visual UI Design](https://jakobnielsenphd.substack.com/p/gestalt-principles)。

## 7. 減少認知負擔

- 優先用使用者已經熟悉的元素（Material 標準元件、常見的圖示與手勢），不要重新定義它們的長相或行為。
- 依據：Jakob 定律：使用者大部分時間花在別的產品上，會帶著那些經驗來用你的產品（[Laws of UX — Jakob's Law](https://lawsofux.com/jakobs-law/)）。

## 8. 簡潔，少即是多

- 文字精簡，一句話只講一件事。
- 裝飾性的圖形越少越好；每個視覺元素都要有它的用途。
- 極簡不是把必要的資訊拿掉，而是拿掉不必要的資訊。
- 依據：同原則 5（[NN/g](https://www.nngroup.com/articles/aesthetic-minimalist-design/)）。
