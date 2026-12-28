#!/usr/bin/env bash
# ドメインモデルと Miro を比べた結果を、PR の1つのコメントに書く。
#
# 目的
#   push のたびにコメントを足すと、どれが今の結果か分からなくなる。前のコメントを書き換えて、いつも1つだけにする。
#   比べられなかったときに何も書かないと、ずれがないと誤解される。「未確認」と書く。
#
# 全体の流れ
#
#   きっかけ: domain-model-check.yml の publish ジョブ。compare ジョブが終わった後（失敗したときも動く）
#     1. トークンや秘密鍵の形をした文字列があれば、公開せずに止める
#     2. 比べている間に新しい push があれば、書かずに終わる
#     3. 結果を表に直す。結果がなければ「未確認」と書く
#     4. 自分が書いた前のコメントがあれば書き換え、なければ作る
#
# 使い方: bash .github/scripts/domain-model-check/post-result.sh
# 使う環境変数: GH_TOKEN、GH_REPO、PR_NUMBER、HEAD_SHA、BOARD（ボードの取得の結果。success なら成功）、
#               RESULT（Claude の答え。失敗したら空）と、GitHub Actions が用意する GITHUB_*
#
# 前提
#   - 自分のコメントは、github-actions[bot] が書き、先頭に下の marker があることで見分ける
#   - 付箋の種類と色の組み合わせは .claude/skills/domain-modeling/SKILL.md と合わせる
set -euo pipefail

marker="<!-- domain-model-check -->"

if [ -n "${RESULT:-}" ] && ! reason=$(bash "$(dirname "$0")/../claude-output/find-secrets.sh" --shapes-only - <<< "$RESULT"); then
  echo "::error::比べた結果に、${reason:-問題がある}ため、中止しました"
  exit 1
fi

if [ "$(gh pr view "$PR_NUMBER" --json headRefOid --jq .headRefOid)" != "$HEAD_SHA" ]; then
  echo "::notice::比べている間に新しい push があったため、書き込みませんでした。新しい版の CI が終わると、もう一度比べます"
  exit 0
fi

run_url="${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"
if [ -z "${RESULT:-}" ]; then
  case "${BOARD:-}" in
    success) why="AI が比べる処理に失敗しました。" ;;
    failure) why="Miro のボードを取得できませんでした。トークンが有効かと、ボードの URL を確かめてください（[手順](${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/blob/main/docs/notes/miro.md)）。" ;;
    *) why="比べる準備の途中で失敗しました。実行ログで原因を確かめて、もう一度動かしてください。" ;;
  esac
  text="## ドメインモデルと Miro の確認: 未確認

${why}ずれがないという意味ではありません。
"
else
  text=$(jq -r '
    # 表を崩さず、「@名前」で無関係の人に通知せず、HTML、画像、リンクとしても表示されないようにする
    def cell: gsub("\\s+"; " ") | gsub("\\\\"; "\\\\") | gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub("(?<c>[|`\\[\\]])"; "\\\(.c)")
      | gsub("@"; "@\u200b") | gsub("://"; ":\u200b//");
    def color: {"アクター": "薄い黄", "コマンド": "青", "集約": "黄", "外部システム": "赤", "イベント": "橙", "ポリシー": "紫", "リードモデル": "黄緑"}[.] // error("知らない付箋の種類");
    def rest: if length > 30 then "\nほかに \(length - 30) 件あります。\n" else "" end;
    (.only_in_miro | length) as $miro | (.only_in_model | length) as $model | (.mismatches | length) as $mismatch
    | "## ドメインモデルと Miro の確認: \(if $miro + $model + $mismatch == 0 then (if (.unchecked | length) > 0 then "比べた範囲ではずれなし" else "ずれなし" end) else "ずれ \($miro + $model + $mismatch)件" end)\n",
      (if $model > 0 then
        "### Miro に付箋を足してください（\($model)件）\n",
        "モデルにあり、Miro にない内容です。Miro に足すか、モデルから消すかを決めてください。\n",
        "| 足す付箋（案） | 種類と色 | 置く場所 | モデルのファイル |", "| --- | --- | --- | --- |",
        (.only_in_model[:30][] | "| \(.text | cell) | \(.kind)（\(.kind | color)） | \(.place | cell) | \(.path | cell) |"), (.only_in_model | rest)
      else empty end),
      (if $miro > 0 then
        "### モデルに入っていない付箋があります（\($miro)件）\n",
        "Miro が更新された可能性があります。手元の Claude Code に「ボードに合わせてドメインモデルを直して」と頼み、一緒に直してください。\n",
        "| 付箋 | 場所 |", "| --- | --- |",
        (.only_in_miro[:30][] | "| \(.note | cell) | \(.detail | cell) |"), (.only_in_miro | rest)
      else empty end),
      (if $mismatch > 0 then
        "### 内容が食い違っています（\($mismatch)件）\n",
        "| Miro | モデル | 決めること |", "| --- | --- | --- |",
        (.mismatches[:30][] | "| \(.miro | cell) | \(.model | cell) | \(.question | cell) |"), (.mismatches | rest)
      else empty end),
      (if $miro + $model + $mismatch > 0 then
        "わざと違う内容にしているなら、モデルの「ボードとの違い（意図したもの）」に理由を書くと、次から出なくなります。\n"
      else empty end),
      (if (.unchecked | length) > 0 then "### 確かめられなかったこと\n", (.unchecked[:30][] | "- \(cell)"), "" else empty end)
  ' <<< "$RESULT")
fi

jq -n --arg marker "$marker" --arg text "$text" --arg sha "${HEAD_SHA:0:7}" --arg run "$run_url" '{body: "\($marker)\n\($text)\n\n---\n`\($sha)` と、確認した時点の Miro を AI が比べた結果です（[実行ログ](\($run))）。マージは止めません。Miro を直した後に比べ直すときは、Actions の「PR - Domain model check」の「Run workflow」で PR の番号を指定してください。"}' > "$RUNNER_TEMP/comment.json"

previous=$(gh api --paginate "repos/${GH_REPO}/issues/${PR_NUMBER}/comments?per_page=100" \
  | jq -rs --arg marker "$marker" '[add[]? | select(.user.login == "github-actions[bot]" and (.body // "" | startswith($marker))) | .id] | last // empty')
if [ -n "$previous" ]; then
  gh api --method PATCH "repos/${GH_REPO}/issues/comments/${previous}" --input "$RUNNER_TEMP/comment.json" --silent
else
  gh api --method POST "repos/${GH_REPO}/issues/${PR_NUMBER}/comments" --input "$RUNNER_TEMP/comment.json" --silent
fi
