#!/usr/bin/env bash
# Claude のレビューの結果を、PR にコメントとして書く。
#
# 目的
#   Claude に PR へ書き込む権限を渡すと、悪意のある差分を読んだときに、承認や余計な書き込みをさせられるおそれがある。
#   Claude の出力を決まった形に直し、このスクリプトだけが「コメント」として書き込む。承認はしない。
#
# 全体の流れ
#
#   きっかけ: ai-review.yml の publish ジョブ。review ジョブの成果物を受け取った後
#     1. トークンや秘密鍵の形をした文字列があれば、公開せずに止める
#     2. レビューの間に新しい push があれば、書かずに終わる
#     3. 指摘を、差分にある行へのコメントにする。差分にない行への指摘は、レビューの本文に書く
#     4. 1つのレビューとしてまとめて書き込む
#
# 使い方: bash .github/scripts/ai-review/post-review.sh
# 使う環境変数: GH_TOKEN、GH_REPO、PR_NUMBER、HEAD_SHA、ROUND（何回目か）、MAX_REVIEWS と、GitHub Actions が用意する GITHUB_* と RUNNER_TEMP
set -euo pipefail

handoff="$RUNNER_TEMP/handoff"
review="$handoff/review.json"

# 差分はすでに公開されているので、Claude が書いたものだけを調べる
status=0
grep -qE 'sk-ant-[A-Za-z0-9_-]{20}|gh[pousr]_[A-Za-z0-9_]{20}|github_pat_[A-Za-z0-9_]{20}|-----BEGIN [A-Z ]*PRIVATE KEY-----' "$review" || status=$?
if [ "$status" != 1 ]; then
  echo "::error::レビューの結果に、トークンや秘密鍵のような文字列が含まれているか、調べられなかったため、中止しました"
  exit 1
fi

if [ "$(gh pr view "$PR_NUMBER" --json headRefOid --jq .headRefOid)" != "$HEAD_SHA" ]; then
  echo "::notice::レビューの間に新しい push があったため、書き込みませんでした。新しい版の CI が終わると、もう一度レビューします"
  exit 0
fi

# コメントを付けられるのは、差分に出ている行（変更後のファイルの行番号）だけ。「パス<タブ>行番号」の一覧にする
lines="$RUNNER_TEMP/lines.txt"
awk '
  /^diff --git / { header = 1; path = ""; next }
  header && /^\+\+\+ / { path = substr($0, 5); sub(/\t$/, "", path); sub(/^b\//, "", path); next }
  /^@@ / { header = 0; split($3, at, ","); line = substr(at[1], 2) + 0; next }
  header { next }
  /^[+ ]/ { print path "\t" line; line++ }
' "$handoff/changes.diff" > "$lines"

run_url="${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"
jq -n --slurpfile review "$review" --rawfile lines "$lines" --arg sha "$HEAD_SHA" --arg run "$run_url" \
  --argjson round "$ROUND" --argjson max "$MAX_REVIEWS" '
  # 「@名前」で無関係の人に通知しないように、間に見えない文字を入れる
  def safe: gsub("(?<a>^|[^A-Za-z0-9_/`.-])@(?<b>[A-Za-z0-9])"; "\(.a)@\u200b\(.b)");
  def text: "**[\(.severity)] \(.title | safe)**\n\n\(.body | safe)";
  ($lines | split("\n") | map(select(. != "") | {(.): true}) | add // {}) as $valid
  | $review[0] as $r
  | [$r.findings[:10][] | . + {inline: ($valid["\(.path)\t\(.line)"] // false)}] as $findings
  | [$findings[] | select(.inline | not)] as $others
  | {
      commit_id: $sha,
      event: "COMMENT",
      comments: [$findings[] | select(.inline) | {path, line, side: "RIGHT", body: text}],
      body: (
        "## AI レビュー（\($round)回目）: "
        + (if ($findings | length) == 0 then "指摘なし" else "指摘 \($findings | length)件" end)
        + "\n\n\($r.summary | safe)\n"
        + (if ($others | length) > 0 then
            "\n### 差分にない行への指摘\n\n" + ([$others[] | "`\(.path):\(.line)`\n\n\(text)\n"] | join("\n"))
          else "" end)
        + (if ($r.findings | length) > 10 then "\n指摘が10件を超えたため、重要な順に10件だけを書きました。\n" else "" end)
        + "\n---\n`\($sha[:7])` を見た結果です（[実行ログ](\($run))）。承認ではありません。"
        + (if $round >= $max then
            "自動のレビューは、この PR ではこれで終わりです。もう一度見てほしいときは、Actions の「AI review」の「Run workflow」で PR の番号を指定してください。"
          else "" end)
      )
    }' > "$RUNNER_TEMP/payload.json"

gh api --method POST "repos/${GH_REPO}/pulls/${PR_NUMBER}/reviews" --input "$RUNNER_TEMP/payload.json" --jq .html_url
