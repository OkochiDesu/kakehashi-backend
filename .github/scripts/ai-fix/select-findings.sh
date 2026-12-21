#!/usr/bin/env bash
# PR に付いた、まだ返信していない指摘を集め、Claude に直させるかどうか決める。
#
# 目的
#   公開のリポジトリでは、知らない人も PR にコメントできる。すべてを Claude に渡すと、悪意のある指示で動くおそれがある。
#   リポジトリの持ち主とレビュー役の bot の指摘だけを、GitHub から読み直して選ぶ。
#
# 全体の流れ
#
#   きっかけ: ai-fix.yml の select ジョブ。レビューが送信された後、PR にコメントが書かれた後、PR の番号を指定した手動の実行
#     1. 対象の PR を探す。開いていない、main 向けではない、fork から作られた PR なら、直さない
#     2. 次のどちらかに当てはまれば、直さないが、人間に理由を知らせる
#          - kakehashi-ai が作った PR ではない
#          - 設定（.github/ や CLAUDE.md など）を変える PR
#     3. 返信していない指摘を集める
#          - 行へのコメント: 解決しておらず、最後に書いたのが kakehashi-ai ではないもの
#          - レビューの本文: 持ち主が書いたものと、レビュー役の「差分にない行への指摘」
#          - PR の会話欄のコメント: 持ち主が書いたもの。人間のアカウントで投稿した Claude の返信（「Claude Code からの返信です。」で始まる）は除く
#     4. 1件もなければ、直さない。2に当てはまり、1件以上あれば、PR に書く理由（notice）を出す
#   結果: ステップの出力に go（true か false）、pr、sha、branch と、2のときは notice を書く。
#         指摘は $RUNNER_TEMP/findings/ の findings.json（返信に使う）と issue.md（Claude が読む）に書く
#
# 使い方: bash .github/scripts/ai-fix/select-findings.sh
# 使う環境変数: GH_TOKEN、GH_REPO、HEAD_BRANCH（レビューされたブランチ。手動では空）、PR_NUMBER（手動とコメントのとき）と、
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
if [ "$GITHUB_EVENT_NAME" = workflow_dispatch ] || [ "$GITHUB_EVENT_NAME" = issue_comment ]; then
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
# 次の2つは直さないが、指摘があれば人間に理由を知らせる。人間には、自動修正が動かなかったことが見えないため
unsupported=""
if [ "$(get .author.login)" != app/kakehashi-ai ]; then
  unsupported="このPRは kakehashi-ai[bot] が作ったものではないため、指摘への自動の対応（AI fix）は行いません。自動で直すのは、AI が作った PR だけです。指摘への対応は、PR を作った人が行ってください。"
else
  files=$(gh api --paginate "repos/${GH_REPO}/pulls/${number}/files?per_page=100" | jq -r '.[] | .filename, .previous_filename // empty')
  if grep -qE '^(\.github|\.claude|\.githooks|\.devcontainer)/|(^|/)CLAUDE\.md$|^mise\.toml$' <<< "$files"; then
    unsupported="このPRは設定（\`.github/\`、\`.claude/\`、\`.githooks/\`、\`.devcontainer/\`、\`CLAUDE.md\`、\`mise.toml\`）を変えるため、指摘への自動の対応（AI fix）は行いません。AI の動きを決めるファイルを、GitHub 上の AI に書き換えさせないためです。指摘への対応は、手元の Claude Code に頼んでください。"
  fi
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
  # 人間のアカウントで投稿した Claude の返信は、この書き出しで始まる（CLAUDE.md の「GitHub での名前」）
  def by_claude: .body // "" | startswith("Claude Code からの返信です。");
  # 返信したレビューの本文とコメントには、目印の HTML コメントが付いている。
  # apply-fix.sh と、手元の Claude Code（CLAUDE.md の「PR の指摘への対応」）が付ける
  [$comments[0][] | select(role(.user.login; .user.type) as $r | $r == "返信" or ($r == "人間" and by_claude)) | .body] as $replies
  | [$replies[] | scan("<!-- ai-fix:review-([0-9]+) -->")[0]] as $answered
  | [$replies[] | scan("<!-- ai-fix:comment-([0-9]+) -->")[0]] as $answered_comments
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
        | {kind: "review", review: .id, place: "レビューの本文", talk: [{role: $role, body}]}),
      ($comments[0][] | role(.user.login; .user.type) as $role
        | select($role == "人間" and (.body | test("\\S")) and (by_claude | not))
        | select((.id | tostring) as $id | $answered_comments | index($id) | not)
        | {kind: "comment", comment: .id, place: "PR のコメント", talk: [{role: $role, body}]})
    ]
  | to_entries | map({id: (.key + 1)} + .value)
' > "$out/findings.json"

count=$(jq length "$out/findings.json")
[ "$count" -gt 0 ] || skip "返信していない指摘がありません"

if [ -n "$unsupported" ]; then
  echo "::notice::自動では直しません: $unsupported"
  run_url="${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"
  {
    echo "go=false"
    echo "pr=$number"
    echo "notice<<NOTICE_END"
    echo "$unsupported"
    echo
    # 件数は書かない。人間の返信は返信として数えないので、人間が作った PR では実際と合わないため
    echo "最後に確かめた版: \`$(get .headRefOid | cut -c1-7)\`（[実行ログ]($run_url)）。このコメントは、指摘が付くたびに書き直します。"
    echo "NOTICE_END"
  } >> "$GITHUB_OUTPUT"
  exit 0
fi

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
