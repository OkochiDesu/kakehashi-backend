#!/usr/bin/env bash
# Issue の状態を表すラベルを、指定した1つに付け替える。状態ではないラベルは変えない。
# ai-implement.yml の start と finish、label-new-issue.yml が使う。
#
# 使い方: set-status.sh [--if-none] <ラベル>
#   --if-none: 状態のラベルがすでにあれば、何もしない
# 使う環境変数: GH_TOKEN、GH_REPO、ISSUE_NUMBER
set -euo pipefail

# 状態を増やすときは、ここと README.md の「Issue の状態」に加え、GitHub の画面でラベルを作る
statuses='["作成中", "確認待ち", "Workflows実行依頼", "Workflows実行中", "PR作成済み"]'

if_none=0
if [ "$1" = --if-none ]; then
  if_none=1
  shift
fi
new="$1"

current=$(gh issue view "$ISSUE_NUMBER" --json labels \
  | jq -r --argjson statuses "$statuses" '.labels[].name | select(IN($statuses[]))')
if [ "$if_none" = 1 ] && [ -n "$current" ]; then
  exit 0
fi

# 一覧ごと置き換えると、同時に人間が変えたほかのラベルを元に戻してしまう。状態のラベルだけを追加・削除する
args=(--add-label "$new")
while IFS= read -r label; do
  if [ -n "$label" ] && [ "$label" != "$new" ]; then
    args+=(--remove-label "$label")
  fi
done <<< "$current"
gh issue edit "$ISSUE_NUMBER" "${args[@]}" > /dev/null
