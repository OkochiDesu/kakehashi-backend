#!/usr/bin/env bash
# 終わった PR から確認中のラベルを外し、人間がマージした PR に目印のラベルを付ける。
#
# 目的
#   マージした後も「PR_確認待ち」などが残ると、ラベルで探したときに、今確認する PR と混ざる。
#   人間がマージした PR と、自動でマージした PR を、一覧で見分けられるようにする。
#
# 全体の流れ
#
#   きっかけ: pr-ready.yml の after-merge ジョブ。マージする PR がないときも動く
#     1. 閉じた PR を、新しい順に200件読む
#     2. 確認中のラベル（STATE_LABELS）が残っていれば外す。マージせずに閉じた PR も同じ
#     3. 人間がマージした PR に、HUMAN_LABEL を付ける。自動でマージした PR には、マージの前に AUTO_LABEL が付いている
#     4. 1回に変えるのは30件まで。残りは次の実行で変える
#   結果: 読み取りか、ラベルの付け外しに失敗したら、終了コード 1。残った PR は、次の実行で変える
#
# 使い方: bash .github/scripts/pr-ready/label-closed-prs.sh
# 使う環境変数: GH_TOKEN、GH_REPO、STATE_LABELS（コンマ区切り）、HUMAN_LABEL、AUTO_LABEL
#
# 前提
#   - 評価の記録（record-metrics）は、ラベルを付けた履歴を読むので、外しても数字は変わらない
#   - AUTO_LABEL は外さない。取り消しの後に自動マージを再開するときに、人間が外す（docs/workflows/auto-merge.md）。
#     外した PR も、マージしたのは App なので、HUMAN_LABEL は付けない
set -euo pipefail

failed=0
changes=$(gh pr list --state closed --limit 200 --json number,state,labels,mergedBy \
  | jq -r --arg states "$STATE_LABELS" --arg human "$HUMAN_LABEL" --arg auto "$AUTO_LABEL" '
    [.[] | [.labels[].name] as $labels
      | {number,
         remove: ([($states | split(","))[] | select(. as $label | $labels | index($label))] | join(",")),
         add: (if .state == "MERGED" and .mergedBy.is_bot == false and ($labels | index($human) or index($auto) | not) then $human else "" end)}
      | select(.remove != "" or .add != "")][:30][] | "\(.number)|\(.add)|\(.remove)"')
[ -n "$changes" ] || { echo "ラベルを変える PR はありません"; exit 0; }
while IFS='|' read -r number add remove; do
  options=()
  [ -z "$add" ] || options+=(--add-label "$add")
  [ -z "$remove" ] || options+=(--remove-label "$remove")
  if gh pr edit "$number" "${options[@]}"; then
    echo "#${number}: 付けた: ${add:-なし}、外した: ${remove:-なし}"
  else
    echo "::error::#${number}: ラベルを変えられませんでした。次の実行でもう一度変えます"
    failed=1
  fi
done <<< "$changes"
exit "$failed"
