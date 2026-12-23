#!/usr/bin/env bash
# 比べる相手にする、main の前の結果を探す。
#
# 目的
#   点数だけを見ても、指示を変えて良くなったか悪くなったかは分からない。今の main にある指示の点数と比べられるようにする。
#
# 全体の流れ
#
#   きっかけ: review-accuracy.yml の report ジョブ
#     1. 前の実行を新しい順に見て、結果の成果物を読む
#     2. main で測ったものか、マージされた PR で測ったもののうち、問題と回数が今と同じで、すべて測れているものを選ぶ
#   結果: 見つかれば <出力先> に書く。なければ何も書かず、終了コード 0
#
# 使い方: bash .github/scripts/review-accuracy/find-baseline.sh <問題の一覧の値> <出力先>
# 使う環境変数: GH_TOKEN、GH_REPO、GITHUB_RUN_ID
#
# 前提
#   - 成果物は90日で消える。見るのは、手動の実行の新しい30件まで
set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
runs=$(gh run list --workflow review-accuracy.yml --event workflow_dispatch --status success --limit 30 --json databaseId --jq '.[].databaseId')
for run in $runs; do
  [ "$run" != "$GITHUB_RUN_ID" ] || continue
  rm -rf "$work/result"
  # 期限が切れて消えた結果は、飛ばして次を見る
  gh run download "$run" --name accuracy-result --dir "$work/result" 2> /dev/null || continue
  jq -e --arg cases "$1" '.cases_id == $cases and .missing == 0' "$work/result/result.json" > /dev/null || continue
  pr=$(jq -r '.pr // empty' "$work/result/result.json")
  if [ -n "$pr" ]; then
    [[ "$pr" =~ ^[1-9][0-9]*$ ]] || continue
    # 閉じた PR や、測った後に push された PR の指示は、main に入っていない
    merged=$(gh pr view "$pr" --json state,headRefOid --jq 'if .state == "MERGED" then .headRefOid else "" end')
    [ "$merged" = "$(jq -r .sha "$work/result/result.json")" ] || continue
  fi
  cp "$work/result/result.json" "$2"
  echo "比べる相手: 実行 $run"
  exit 0
done
echo "比べる相手になる結果はありません"
