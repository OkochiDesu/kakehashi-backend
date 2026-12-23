#!/usr/bin/env bash
# 人間がレビューしてよい PR に、確認が要るかどうかの判定をラベルで付ける。
#
# 目的
#   影響の小さい PR を人間が見ずにマージできるようにする前に、判定が当たっているかを確かめたい。
#   判定をラベルで残し、人間の指摘があったかと比べられるようにする。今は、どちらの判定でも人間がマージする。
#
# 全体の流れ
#
#   きっかけ: pr-ready.yml。ラベル「PR_確認待ち」を付け外しした後
#     1. 開いている、main 向けの、このリポジトリのブランチの PR を集める
#     2. 「PR_確認待ち」（READY_LABEL）がなければ、判定のラベルを外す。CI や AI レビューの途中で、判定できないため
#     3. あれば、次をすべて満たすときだけ「確認不要」、1つでも外れれば「要確認」にする
#          - kakehashi-ai が作った PR
#          - 変えたファイルが、すべて任せてよいもの         … list-files-to-review.sh
#          - AI レビューが MAX_REVIEWS 回以内（手動の実行も数える）で、今の版の最後のレビューが「指摘なし」
#          - 人間のコメントが1つもない
#   結果: PR ごとに、判定と理由を表示する。GitHub からの読み取りか書き込みに失敗したら、終了コード 1。そのときは「確認不要」を付けない
#
# 使い方: bash .github/scripts/pr-impact/update-impact-label.sh
# 使う環境変数: GH_TOKEN、GH_REPO、READY_LABEL、SKIP_LABEL（確認不要）、NEEDED_LABEL（要確認）、REVIEWER（レビュー役の bot の名前）、MAX_REVIEWS
#
# 前提
#   - 「指摘なし」は、レビューの本文の1行目で見分ける。1行目は、Claude ではなく ai-review/post-review.sh が書く
#   - 判定の理由は docs/adr/infra-0023-pr-impact.md
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
owner="${GH_REPO%/*}"
failed=0

# 人間の確認が要る理由を1つ返す。要らなければ何も返さない。読み取りに失敗したら、終了コード 1
# コマンド置換の中では set -e が効かないので、読み取りのたびに失敗を確かめる
needed_reason() { # needed_reason <PR の JSON>
  local pr="$1" number sha files reviews humans
  number=$(jq -r .number <<< "$pr")
  sha=$(jq -r .headRefOid <<< "$pr")
  [ "$(jq -r '.author.login' <<< "$pr")" = app/kakehashi-ai ] || { echo "kakehashi-ai が作った PR ではない"; return 0; }

  files=$(bash "$here/list-files-to-review.sh" "$number") || return 1
  [ -z "$files" ] || { echo "人間が確かめるファイルがある（$(head -n 1 <<< "$files") など $(wc -l <<< "$files" | tr -d ' ')件）"; return 0; }

  reviews=$(gh api --paginate "repos/${GH_REPO}/pulls/${number}/reviews?per_page=100" | jq -s '[add[]?]') || return 1
  local result
  result=$(jq -r --arg reviewer "$REVIEWER" --arg sha "$sha" --argjson max "$MAX_REVIEWS" '
    [.[] | select(.user.login == $reviewer)] | sort_by(.submitted_at) | last as $last
    | if length == 0 or $last.commit_id != $sha then "今の版の AI レビューがない"
      elif length > $max then "AI レビューが\($max)回で終わらなかった"
      elif ($last.body // "" | split("\n")[0] | test("^## AI レビュー（[^）]*）: 指摘なし\\r?$") | not) then "AI レビューの指摘がある"
      else "" end' <<< "$reviews") || return 1
  [ -z "$result" ] || { echo "$result"; return 0; }

  # 人間のアカウントで投稿した Claude の返信は、人間のコメントに数えない（CLAUDE.md の「GitHub での名前」）
  humans=$({ echo "$reviews" && gh api --paginate "repos/${GH_REPO}/issues/${number}/comments?per_page=100" \
    && gh api --paginate "repos/${GH_REPO}/pulls/${number}/comments?per_page=100"; } \
    | jq -s --arg owner "$owner" '[add[]? | select(.user.type == "User" and (.body // "" | test("\\S")))
        | select((.user.login == $owner and (.body | startswith("Claude Code からの返信です。"))) | not)] | length') || return 1
  [ "$humans" = 0 ] || { echo "人間のコメントがある（${humans}件）"; return 0; }
}

set_label() { # set_label <PR の JSON> <ラベル> <付けるなら true>
  local number has
  number=$(jq -r .number <<< "$1")
  has=$(jq --arg label "$2" 'any(.labels[]; .name == $label)' <<< "$1")
  [ "$has" != "$3" ] || return 0
  if [ "$3" = true ]; then gh pr edit "$number" --add-label "$2"; else gh pr edit "$number" --remove-label "$2"; fi
}

prs=$(gh pr list --state open --base main --limit 100 --json number,author,headRefOid,isCrossRepository,labels \
  | jq -c '.[] | select(.isCrossRepository | not)')
while IFS= read -r pr; do
  [ -n "$pr" ] || continue
  number=$(jq -r .number <<< "$pr")
  skip=false needed=false
  if [ "$(jq --arg label "$READY_LABEL" 'any(.labels[]; .name == $label)' <<< "$pr")" = false ]; then
    echo "#${number}: まだ判定しません（${READY_LABEL} がない）"
  elif ! reason=$(needed_reason "$pr"); then
    echo "::error::#${number}: GitHub から読み取れなかったので、要確認にします"
    needed=true
    failed=1
  elif [ -n "$reason" ]; then
    echo "#${number}: 要確認（${reason}）"
    needed=true
  else
    echo "#${number}: 確認不要"
    skip=true
  fi
  # 外す方を先にして、2つが同時に付いている時間を作らない
  if [ "$skip" = true ]; then
    { set_label "$pr" "$NEEDED_LABEL" false && set_label "$pr" "$SKIP_LABEL" true; } || failed=1
  else
    { set_label "$pr" "$SKIP_LABEL" false && set_label "$pr" "$NEEDED_LABEL" "$needed"; } || failed=1
  fi
done <<< "$prs"

if [ "$failed" = 1 ]; then echo "::error::判定できなかった PR か、ラベルを付け外しできなかった PR があります。実行ログの「Re-run jobs」でやり直してください"; fi
exit "$failed"
