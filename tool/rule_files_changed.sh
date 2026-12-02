#!/bin/bash
# 列出相對 HEAD 有變動的「檢查規則檔」（AI測試原則.md §3）。
# 規則檔清單只寫在 .claude/settings.json 的 permissions.ask（Edit(...) 項目），這裡照讀。
# 只列不判斷：有沒有變動都 exit 0（讀不到清單才失敗），沒有變動就不輸出。輸出是 git status --porcelain 格式。
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

paths=$(/usr/bin/jq -r '.permissions.ask[] | capture("^Edit\\(/(?<p>.*)\\)$").p' .claude/settings.json)
pathspecs=()
while IFS= read -r path; do
  pathspecs+=(":(glob)$path")
done <<< "$paths"

git status --porcelain --untracked-files=all -- "${pathspecs[@]}"
