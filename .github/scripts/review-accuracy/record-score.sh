#!/usr/bin/env bash
# レビューの結果を正解と照らし合わせる材料を作り、照らし合わせた結果を点数のファイルにする。
#
# 目的
#   同じ問題でも、AI の書き方は毎回変わるので、文字の一致では採点できない。同じ問題を指しているかの判断だけを Claude に任せる。
#   Claude の返事をそのまま信じると、正解の抜けや、ない番号が点数に混ざるので、形を確かめてから数える。
#
# 全体の流れ
#
#   きっかけ: review-accuracy.yml の review ジョブ。レビューの後に2回
#     material: 正解と指摘を .ai/grade/material.json に書く。どちらかが0件なら、照らし合わせる必要がないので judge=false を出す
#     score:    JUDGED（照らし合わせた結果）を確かめ、見つけた正解を数えて、点数のファイルを書く
#   結果: score は $RUNNER_TEMP/score/<問題の名前>-<何回目か>.json を書く。返事の形が正しくなければ終了コード 1
#
# 使い方: bash .github/scripts/review-accuracy/record-score.sh <material|score> <問題の名前> <何回目か>
# 使う環境変数: RUNNER_TEMP、GITHUB_OUTPUT（material）、JUDGED、COST_USD（score）
#
# 前提
#   - レビューの結果が $RUNNER_TEMP/review.json にある
set -euo pipefail

case_file=".github/scripts/review-accuracy/cases/$2/case.json"
review="$RUNNER_TEMP/review.json"

case "$1" in
  material)
    mkdir -p .ai/grade
    jq --slurpfile review "$review" '{
      expected: [.expected[] | {id, path, problem}],
      findings: [$review[0].findings | to_entries[] | {number: (.key + 1)} + (.value | {path, title, problem, scenario})]
    }' "$case_file" > .ai/grade/material.json
    jq -r '"judge=\((.expected | length) > 0 and (.findings | length) > 0)"' .ai/grade/material.json >> "$GITHUB_OUTPUT"
    ;;
  score)
    mkdir -p "$RUNNER_TEMP/score"
    jq -e --arg name "$2" --argjson run "$3" --argjson cost "${COST_USD:-0}" --slurpfile review "$review" \
      --argjson judged "${JUDGED:-null}" '
      [.expected[].id] as $ids
      | ($review[0].findings | length) as $count
      | (if ($ids | length) == 0 or $count == 0 then []
         elif $judged == null then error("照らし合わせた結果がありません")
         elif ([$judged.results[].id] | sort) != ($ids | sort) then error("照らし合わせた結果に、正解の抜けか重なりがあります")
         elif any($judged.results[].finding; . != 0 and (. < 1 or . > $count)) then error("ない番号の指摘を指しています")
         else [$judged.results[] | select(.finding > 0) | .id] end) as $found
      | {case: $name, run: $run, expected: $ids, found: $found, findings: $count, cost_usd: $cost}
    ' "$case_file" > "$RUNNER_TEMP/score/$2-$3.json"
    cat "$RUNNER_TEMP/score/$2-$3.json"
    ;;
  *) echo "使い方: record-score.sh <material|score> <問題の名前> <何回目か>" >&2; exit 2 ;;
esac
