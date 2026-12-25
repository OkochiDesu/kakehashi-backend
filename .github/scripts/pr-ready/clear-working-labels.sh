#!/usr/bin/env bash
# AI が動いていないのに残っている「PR_AIレビュー中」と「PR_AI修正中」を、開いている PR から外す。
#
# 目的
#   2つのラベルは、AI を動かすワークフローが自分で付け、終わると外す。
#   GitHub の障害などで外すジョブが動かないと、ラベルが残り、人間は終わった作業を待ち続ける。
#
# 全体の流れ
#
#   きっかけ: pr-ready.yml の update ジョブ
#     1. ラベルが付いた、開いている PR を探す。なければ終わる
#     2. そのラベルを付けるワークフローに、終わっていない実行があるか調べる
#     3. 1つもなければ外す。あれば、どの PR の実行かが分からないので、外さずに次の実行で調べ直す
#   結果: 読み取りか、ラベルを外すのに失敗したら、残りを調べた後で終了コード 1
#
# 使い方: bash .github/scripts/pr-ready/clear-working-labels.sh
# 使う環境変数: GH_TOKEN、GH_REPO、REVIEWING_LABEL（AI レビュー）、FIXING_LABEL（自動修正と、競合の解消）
#
# 前提
#   - 先に PR のラベルを、後で実行を読む。逆にすると、その間に始まった実行のラベルを外してしまう
set -euo pipefail

failed=0
clear_label() { # clear_label <ラベル> <ワークフローのファイル...>
  local label="$1" prs number workflow running
  shift
  prs=$(gh pr list --state open --label "$label" --limit 100 --json number --jq '.[].number') || return 1
  [ -n "$prs" ] || return 0
  for workflow in "$@"; do
    running=$(gh run list --workflow "$workflow" --limit 50 --json status --jq 'any(.[]; .status != "completed")') || return 1
    [ "$running" = false ] || { echo "${label}: ${workflow} が動いているので、そのままにします"; return 0; }
  done
  for number in $prs; do
    gh pr edit "$number" --remove-label "$label" || return 1
    echo "#${number}: ${label} を外しました（AI が動いていないため）"
  done
}

clear_label "$REVIEWING_LABEL" ai-review.yml || failed=1
clear_label "$FIXING_LABEL" ai-fix.yml ai-resolve-conflict.yml || failed=1
if [ "$failed" = 1 ]; then echo "::error::AI の作業中のラベルを、調べられないか外せなかった PR があります。次の実行でもう一度調べます"; fi
exit "$failed"
