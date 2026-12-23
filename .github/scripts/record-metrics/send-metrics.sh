#!/usr/bin/env bash
# 数えた数字を、Langfuse に送る。
#
# 目的
#   ファイルの数字を並べるだけでは、良くなっているか、どこで時間を使ったかが分かりにくい。
#   Langfuse の画面で、PR ごとの流れと、数字の移り変わりを見られるようにする。
#
# 全体の流れ
#
#   きっかけ: record-metrics.yml の send ジョブ。collect ジョブの成果物を受け取った後
#     1. 1つの PR を、1つのトレース（ひと続きの記録）にして送る。Claude が動いた分は、その中に並べる … build-trace.jq
#     2. 4つの項目を、そのトレースの点数（score）として送る … build-scores.jq
#   結果: 1件でも受け付けられなければ、終了コード 1 にする。同じ PR は同じ番号で送るので、やり直しても点数は増えない
#
# 使い方: bash .github/scripts/record-metrics/send-metrics.sh <数えたファイルのフォルダ>
# 使う環境変数: LANGFUSE_BASE_URL、LANGFUSE_PROJECT_ID、LANGFUSE_SECRET_KEY、GH_REPO と、GitHub Actions が用意する RUNNER_TEMP
#
# 前提
#   - 送るのは、番号、数字、時刻、決まった語だけ。PR、Issue、コメントの文章は送らない
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
if [ -z "$LANGFUSE_PROJECT_ID" ] || [ -z "$LANGFUSE_SECRET_KEY" ]; then
  echo "::error::Langfuse の鍵かプロジェクトの ID がありません。Environment「langfuse」に登録してください（docs/notes/github-actions.md）"
  exit 1
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# 鍵をコマンドの引数に書くと、ほかのプロセスから見えるので、ファイルで渡す
(umask 077; printf 'Authorization: Bearer %s\nlangfuse-project-id: %s\nx-langfuse-ingestion-version: 4\nContent-Type: application/json\n' \
  "$LANGFUSE_SECRET_KEY" "$LANGFUSE_PROJECT_ID" > "$work/headers")

send() { # send <パス> <送るファイル> : 応答を response に書き、HTTP の番号を出す
  curl -sS --max-time 30 -o "$work/response" -w '%{http_code}' -H "@$work/headers" --data-binary "@$2" "$LANGFUSE_BASE_URL$1"
}

failed=0
for file in "$1"/*.json; do
  pr=$(jq .pr "$file")
  # トレースの番号は16バイト。リポジトリと PR の番号から決め、送り直しても同じにする
  trace=$(printf '%s#%s' "$GH_REPO" "$pr" | sha256sum | cut -c1-32)
  jq -f "$here/build-trace.jq" --arg trace "$trace" "$file" > "$work/trace.json"
  jq -f "$here/build-scores.jq" --arg trace "$trace" "$file" > "$work/scores.json"
  code=$(send /api/public/otel/v1/traces "$work/trace.json") || code=000
  # 一部だけ受け付けたときも 200 が返る
  if [[ "$code" != 2* ]] || ! jq -e '(.partialSuccess.rejectedSpans // 0 | tonumber) == 0' "$work/response" > /dev/null; then
    echo "::error::#$pr のトレースを送れませんでした（HTTP $code）"
    failed=1
    continue
  fi
  code=$(send /api/public/scores "$work/scores.json") || code=000
  # 207 は、一部の点数だけを受け付けたとき
  if [ "$code" != 200 ] && [ "$code" != 202 ]; then
    echo "::error::#$pr の点数を送れませんでした（HTTP $code）"
    failed=1
    continue
  fi
  echo "#$pr を送りました"
done
exit "$failed"
