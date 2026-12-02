---
name: verify-change
description: 改完 lib/ 要宣告完成前的檢查分工：開檢查 subagent 判 PASS/FAIL，FAIL 再開測試 subagent 補失敗測試並修好。Use when a change is implemented and about to be reported done, or the user says 檢查/驗收.
---

# 檢查分工

依據：專案根目錄 `AI測試原則.md` §3「檢查時的分工」、§5、§6。

主 agent 是**調度者**：收集材料、開 subagent、記錄結果。「通過」由檢查 subagent 判，主 agent 只核對它給的證據是否屬實。

規則檔（lint、CI、本 skill、權限清單）清單寫在 `.claude/settings.json` 的 `permissions.ask`，寫入它們會跳出詢問等人同意。測試 `test/` 不跳詢問：人批准修改方向就等於同意寫測試。兩者的變動與擋不到的寫法都由 `tool/rule_files_changed.sh` 事後列出。

## 一輪的步驟

1. **收集**（主 agent，只跑不判斷）：
   - `flutter test`、`flutter analyze` 的輸出
   - `tool/rule_files_changed.sh` 的輸出
   - `git diff HEAD` 加上新增檔的內容
   - 這次改動對應的 spec 段落（完成標準）

   完成條件：四份材料都在手上。

2. **開檢查 subagent**：每輪新開、前景跑。prompt 只放第 1 步的材料，加上下面這段；寫程式時的推理、試過的做法一律不放。

   > 你是檢查員，只看成品。依序：
   > 1. 看「規則檔變動」：既有的測試、lint、CI 設定、`.claude/` 檔被修改或刪除 → FAIL。新增的測試檔列出檔名即可。
   > 2. 對照完成標準逐條判斷 diff 是否做到；測試或 analyze 有新增失敗 → FAIL。
   > 3. 找針對測試輸入寫的特例（hardcode）。
   > 回報第一行 `PASS` 或 `FAIL`，之後每個判斷附證據：檔案:行號，或輸出原文。

   完成條件：拿到 PASS/FAIL 與證據。

3. **PASS**：主 agent 打開證據指到的行與輸出，確認屬實 → 打勾 CHECKLIST → 回報人，回報裡列出規則檔變動。證據對不上 → 當作 FAIL。

4. **FAIL**：開測試 subagent（前景跑）。給它檢查員的 FAIL 項目與證據，要它：
   1. 寫一個重現問題的失敗測試，跑一次確認紅。
   2. 只改 `lib/` 修到綠；既有測試保持原樣。
   3. 回報測試檔、紅與綠的輸出。

   然後回第 1 步開新的一輪。每輪換一個假設（§5），同一個修法重試不算新的一輪。

5. **第 3 輪仍 FAIL**：停止，回報人：三輪各自的假設、失敗輸出、目前的猜測。

## 檢查員人數

每輪 1 個。人發現檢查員的判斷和自己的對不上時，改成每輪 3 個取多數，並修改第 2 步的檢查員指示（§6）。
