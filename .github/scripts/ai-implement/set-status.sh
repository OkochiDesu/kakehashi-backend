#!/usr/bin/env bash
# Issue の状態を表すラベルを、指定した1つに付け替える。
#
# 目的
#   状態のラベルを別々の場所で付け外しすると、2つ付いたり、古いものが残ったりして、今の状態が分からなくなる。
#   付け替えを1か所にまとめ、いつも1つだけにする。
#
# 全体の流れ
#
#   きっかけ: ai-implement.yml の start と finish、confirm-start.sh、label-new-issue.yml
#     1. 今付いている状態のラベルを調べる
#     2. 新しいラベルを付け、前の状態のラベルを外す
#
# 使い方: bash .github/scripts/ai-implement/set-status.sh [--if-none] <ラベル>
#           --if-none: 状態のラベルがすでにあれば、何もしない
# 使う環境変数: GH_TOKEN、GH_REPO、ISSUE_NUMBER
#
# 前提
#   - 状態ではないラベルは変えない
set -euo pipefail

# 先頭の番号は、進む順番を表す。名前を変えるときや増やすときは、README.md の「Issue の状態」と GitHub のラベルも直す
statuses='["Issue_01_作成中", "Issue_02_確認待ち", "Issue_03_Workflows実行依頼", "Issue_04_Workflows実行中", "Issue_05_PR作成済み"]'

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
