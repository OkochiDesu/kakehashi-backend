#!/usr/bin/env bash
# 1回ごとの点数をまとめ、前の結果と並べた表を作る。
#
# 目的
#   同じ条件でも点数は毎回変わる。繰り返した分を合わせて数え、何が悪くなったかを問題ごとに読めるようにする。
#
# 全体の流れ
#
#   きっかけ: review-accuracy.yml の report ジョブ。すべてのレビューが終わった後
#     1. 点数のファイルを集め、見つけた数、問題のない差分への指摘の数、使用量を数える
#     2. 比べる相手があれば、同じ数字を並べる
#     3. PR を試したときは、合格か要確認かを書く。基準は docs/workflows/review-accuracy.md の「合格の基準」。測れなかった回があるか、比べる相手がなければ判定しない
#   結果: 出力先に result.json（次の比較に使う）と report.md（PR に書く文章）を書く。1つも測れていなければ終了コード 1
#
# 使い方: bash .github/scripts/review-accuracy/report-results.sh <点数のフォルダ> <比べる相手の result.json> <出力先のフォルダ>
# 使う環境変数: CASES_ID（問題の一覧の値）、CONFIG_ID（試した版の設定の値）、RUNS（1問の回数）、TARGET_SHA（試した版）、PR_NUMBER（main を試したときは空）、RUN_URL
set -euo pipefail

cases=$(cd "$(dirname "$0")/cases" && pwd)
mkdir -p "$3"
find "$1" -name '*.json' -exec cat {} + | jq -s . > "$3/scores.json"
[ "$(jq length "$3/scores.json")" -gt 0 ] || { echo "::error::1つも測れませんでした"; exit 1; }

for file in "$cases"/*/case.json; do
  jq --arg name "$(basename "$(dirname "$file")")" '{name: $name, pr, expected}' "$file"
done | jq -s --slurpfile scores "$3/scores.json" --arg cases_id "$CASES_ID" --arg config_id "$CONFIG_ID" --argjson runs "$RUNS" --arg sha "$TARGET_SHA" --arg pr "$PR_NUMBER" '
  sort_by(.pr) as $cases
  | $scores[0] as $scores
  | {
      cases_id: $cases_id, config_id: $config_id, runs: $runs, sha: $sha, pr: (if $pr == "" then null else ($pr | tonumber) end),
      missing: (($cases | length) * $runs - ($scores | length)),
      problems: [$cases[] | .name as $name | .pr as $from | .expected[] | . as $e | [$scores[] | select(.case == $name)] as $s
        | {case: $name, from: $from, id, problem, found: ([$s[] | select(any(.found[]; . == $e.id))] | length), measured: ($s | length)}],
      clean: [$cases[] | select(.expected == []) | .name as $name | [$scores[] | select(.case == $name)] as $s
        | {case: $name, from: .pr, findings: ([$s[].findings] | add // 0), measured: ($s | length)}],
      cost_usd: ([$scores[].cost_usd] | add)
    }' > "$3/result.json"
rm "$3/scores.json"

baseline="$2"
[ -s "$baseline" ] || { baseline="$3/none"; echo null > "$baseline"; }
jq -r --slurpfile baseline "$baseline" --arg url "$RUN_URL" '
  def rate: if .measured == 0 then "測れず" else "\(.found) / \(.measured)" end;
  def total: {found: ([.problems[].found] | add), measured: ([.problems[].measured] | add)}
    | if .measured == 0 then "測れず" else "\(.found) / \(.measured)（\(100 * .found / .measured | round)%）" end;
  def wrong: "\([.clean[].findings] | add) 件（\([.clean[].measured] | add) 回）";
  def cost: "$\(.cost_usd * 100 | round / 100)";
  def verdict($before):
    (([$before.problems[].found] | add) - ([.problems[].found] | add)) as $lost
    | (([.clean[].findings] | add) - ([$before.clean[].findings] | add)) as $more
    | [ (if $lost >= 3 then "見つけた回数が \($lost) 回減りました" else empty end),
        (if $more >= 2 then "問題のない差分への指摘が \($more) 件増えました" else empty end) ]
    | if . == [] then "**判定: 合格**（見つけた回数の減りが2回以内で、問題のない差分への指摘の増えが1件以内）"
      else "**判定: 要確認**（\(join("。"))）。マージは止まりません。下の表で、何が変わったかを確かめてください。" end;
  . as $now | $baseline[0] as $before
  | (if $before then "| \($before.sha[:7]) |" else "| なし |" end) as $head
  | "## AI レビューの精度テスト",
    "",
    "`\(.sha[:7])` の AI レビューに、過去の PR を \($now.runs) 回ずつレビューさせた結果です（[実行ログ](\($url))）。",
    (if .missing > 0 then "", "> [!WARNING]", "> \(.missing) 回は途中で失敗し、測れていません。下の数字には入っていません。" else empty end),
    (if $before then empty else "", "比べる相手（`main` の結果）がありません。良くなったか悪くなったかは、この結果だけでは分かりません。" end),
    (if .pr == null then empty
      elif $before == null or .missing > 0 then "", "**判定: なし**（比べる相手がないか、測れていない回があるため）"
      else "", verdict($before) end),
    "",
    "| 項目 | 変える前 | この版 |", "| --- | --- | --- |",
    "| 版 \($head) `\(.sha[:7])` |",
    "| 分かっている問題を見つけた回数（多いほど良い） | \(if $before then ($before | total) else "なし" end) | \(total) |",
    "| 問題のない差分への指摘（少ないほど良い） | \(if $before then ($before | wrong) else "なし" end) | \(wrong) |",
    "| 使用量（API の料金に換算。実際の請求ではない） | \(if $before then ($before | cost) else "なし" end) | \(cost) |",
    "",
    "<details>", "<summary>問題ごとの結果</summary>", "",
    "| PR | 見つけてほしい問題 | 変える前 | この版 |", "| --- | --- | --- | --- |",
    (.problems[] | . as $p
      | "| #\(.from) | \(.problem | gsub("\\|"; "\\|")) | \([$before.problems[]? | select(.case == $p.case and .id == $p.id) | rate][0] // "なし") | \(rate) |"),
    "", "</details>",
    "",
    "- 同じ版でも、結果は毎回少し変わります。1〜2回の差は、変えたことの影響とは限りません。",
    "- 問題のない差分への指摘は、内容が正しいこともあります。増えたときは、実行ログの成果物で中身を確かめてください。"
' "$3/result.json" > "$3/report.md"
rm -f "$3/none"
cat "$3/report.md"
