#!/usr/bin/env bash
# PR に付いた、まだ返信していない指摘を集め、Claude に直させるかどうか決める。
#
# 目的
#   公開のリポジトリでは、知らない人も PR にコメントできる。すべてを Claude に渡すと、悪意のある指示で動くおそれがある。
#   リポジトリの持ち主とレビュー役の bot の指摘だけを、GitHub から読み直して選ぶ。
#
# 全体の流れ
#
#   きっかけ: ai-fix.yml の select ジョブ。レビューが送信された後か、PR の番号を指定した手動の実行
#     1. 対象の PR を探す。次のどれかに当てはまれば、直さない
#          - 開いていない、main 向けではない、fork から作られた、kakehashi-ai が作った PR ではない
#          - 設定（.github/ や CLAUDE.md など）を変える PR
#     2. 返信していない指摘を集める
#          - 行へのコメント: 解決しておらず、最後に書いたのが kakehashi-ai ではないもの
#          - レビューの本文: 持ち主が書いたものと、レビュー役の「差分にない行への指摘」
#     3. 1件もなければ、直さない
#   結果: ステップの出力に go（true か false）、pr、sha、branch を書く。
#         指摘は $RUNNER_TEMP/findings/ の findings.json（返信に使う）と issue.md（Claude が読む）に書く
#
# 使い方: bash .github/scripts/ai-fix/select-findings.sh
# 使う環境変数: GH_TOKEN、GH_REPO、HEAD_BRANCH（レビューされたブランチ。手動では空）、PR_NUMBER（手動のとき）と、
#               GitHub Actions が用意する GITHUB_* と RUNNER_TEMP
#
# 前提
#   - 設定のファイルの一覧は、apply-fix.sh と同じにする
set -euo pipefail

skip() { # skip <理由>
  echo "::notice::自動では直しません: $1"
  echo "go=false" >> "$GITHUB_OUTPUT"
  exit 0
}

out="$RUNNER_TEMP/findings"
mkdir -p "$out"

fields=number,state,title,body,headRefName,headRefOid,baseRefName,isCrossRepository,author
if [ "$GITHUB_EVENT_NAME" = workflow_dispatch ]; then
  pr=$(gh pr view "$PR_NUMBER" --json "$fields")
else
  # fork にも同じ名前のブランチを作れるので、このリポジトリのものだけを選ぶ
  pr=$(gh pr list --head "$HEAD_BRANCH" --state open --json "$fields" | jq 'map(select(.isCrossRepository | not))[0] // empty')
  [ -n "$pr" ] || skip "開いている PR がありません"
fi
get() { jq -r "$1" <<< "$pr"; }
number=$(get .number)

[ "$(get .state)" = OPEN ] || skip "PR が開いていません"
[ "$(get .baseRefName)" = main ] || skip "main 向けの PR ではありません"
[ "$(get .isCrossRepository)" = false ] || skip "fork から作られた PR です"
[ "$(get .author.login)" = app/kakehashi-ai ] || skip "kakehashi-ai が作った PR ではありません"

files=$(gh api --paginate "repos/${GH_REPO}/pulls/${number}/files?per_page=100" | jq -r '.[] | .filename, .previous_filename // empty')
if grep -qE '^(\.github|\.claude|\.githooks|\.devcontainer)/|(^|/)CLAUDE\.md$|^mise\.toml$' <<< "$files"; then
  skip "設定を変える PR です。手元の Claude Code に頼んでください"
fi

# shellcheck disable=SC2016 # $ で始まるのは GraphQL の変数
query='query($owner: String!, $name: String!, $number: Int!, $endCursor: String) {
  repository(owner: $owner, name: $name) { pullRequest(number: $number) {
    reviewThreads(first: 50, after: $endCursor) {
      pageInfo { hasNextPage endCursor }
      nodes { id isResolved path line originalLine
        comments(first: 100) { nodes { databaseId body author { login __typename } } } }
    }
  } }
}'
gh api graphql --paginate -f query="$query" -f owner="${GH_REPO%/*}" -f name="${GH_REPO#*/}" -F number="$number" \
  | jq -s '[.[].data.repository.pullRequest.reviewThreads.nodes[]]' > "$RUNNER_TEMP/threads.json"
gh api --paginate "repos/${GH_REPO}/pulls/${number}/reviews?per_page=100" | jq -s add > "$RUNNER_TEMP/reviews.json"
gh api --paginate "repos/${GH_REPO}/issues/${number}/comments?per_page=100" | jq -s add > "$RUNNER_TEMP/comments.json"

jq -n --arg owner "$GITHUB_REPOSITORY_OWNER" \
  --slurpfile threads "$RUNNER_TEMP/threads.json" --slurpfile reviews "$RUNNER_TEMP/reviews.json" --slurpfile comments "$RUNNER_TEMP/comments.json" '
  # 信用する相手だけに役割を付ける。ほかの人のコメントは、Claude に渡さない
  def role($login; $type):
    if $type == "User" and $login == $owner then "人間"
    elif $type == "Bot" and ($login | sub("\\[bot\\]$"; "")) == "kakehashi-reviewer" then "AI レビュー"
    elif $type == "Bot" and ($login | sub("\\[bot\\]$"; "")) == "kakehashi-ai" then "返信"
    else null end;
  # 返信したレビューの本文には、apply-fix.sh が目印を付けている
  ([$comments[0][] | select(role(.user.login; .user.type) == "返信") | .body | scan("<!-- ai-fix:review-([0-9]+) -->")[0]]) as $answered
  | [
      ($threads[0][] | select(.isResolved | not)
        | . as $thread
        | [.comments.nodes[] | {id: .databaseId, role: role(.author.login; .author.__typename), body} | select(.role)] as $talk
        | select(($talk | length) > 0 and $talk[0].role != "返信" and $talk[-1].role != "返信")
        | {kind: "thread", node: $thread.id, comment: $thread.comments.nodes[0].databaseId, seen: ($thread.comments.nodes | length),
           human: any($talk[]; .role == "人間"),
           place: "\($thread.path):\($thread.line // $thread.originalLine // "行は不明")", talk: ($talk | map({role, body}))}),
      ($reviews[0][] | role(.user.login; .user.type) as $role
        | select(($role == "人間" and (.state == "COMMENTED" or .state == "CHANGES_REQUESTED") and (.body | test("\\S")))
            or ($role == "AI レビュー" and (.body | contains("### 差分にない行への指摘"))))
        | select((.id | tostring) as $id | $answered | index($id) | not)
        | {kind: "review", review: .id, place: "レビューの本文", talk: [{role: $role, body}]})
    ]
  | to_entries | map({id: (.key + 1)} + .value)
' > "$out/findings.json"

count=$(jq length "$out/findings.json")
[ "$count" -gt 0 ] || skip "返信していない指摘がありません"

{
  echo "# 依頼: PR の指摘に対応する"
  echo
  jq -r '.[] | "## 指摘 \(.id)（\(.place)）\n\n" + ([.talk[] | "**\(.role)**: \(.body)\n"] | join("\n"))' "$out/findings.json"
  echo "---"
  echo
  echo "# 参考: 指摘された PR の説明"
  echo
  get '"タイトル: " + .title + "\n\n" + .body'
} > "$out/issue.md"

echo "指摘 ${count}件に対応します: #${number}"
{
  echo "go=true"
  echo "pr=$number"
  echo "sha=$(get .headRefOid)"
  echo "branch=$(get .headRefName)"
} >> "$GITHUB_OUTPUT"
