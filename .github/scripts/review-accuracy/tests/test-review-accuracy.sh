#!/usr/bin/env bash
# AI レビューの精度テスト（review-accuracy/）を試す。
#
# 目的
#   採点を間違えたり、答えの見える場所で測ったりすると、悪くなった AI レビューを「良くなった」と判断してしまう。
#   Claude を動かす部分のほかを、偽の GitHub と小さなリポジトリで確かめる。
#
# 全体の流れ
#
#   きっかけ: ci.yml の check ジョブ、または手元での実行
#     1. 設定の読み取り、問題の準備、採点、比べる相手の選び方、表の作り方を、場面ごとに期待と比べる
#     2. 問題のファイルの形と、review-accuracy.yml と ai-review.yml の食い違いを確かめる
#   結果: 1つでも期待と違えば、すべて試した後で終了コード 1 にする
#
# 使い方: bash .github/scripts/review-accuracy/tests/test-review-accuracy.sh
set -u

scripts=$(cd "$(dirname "$0")/.." && pwd)
root=$(cd "$scripts/../../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0

check() { # check <説明> <期待> <実際>
  if [ "$2" = "$3" ]; then echo "OK  $1"; else echo "NG  $1（期待: $2、実際: $3）"; failures=$((failures + 1)); fi
}
value() { jq -c "$1" "$2"; } # value <式> <ファイル>

# --- 設定の読み取り ---
copy="$work/copy"
reset() {
  rm -rf "$copy"
  mkdir -p "$copy/.github/workflows" "$copy/.claude/skills/tech-writing"
  cp "$root/.github/workflows/ai-review.yml" "$copy/.github/workflows/"
  cp "$root/.claude/skills/tech-writing/SKILL.md" "$copy/.claude/skills/tech-writing/"
}
read_config() { bash "$scripts/read-review-config.sh" "$copy" "$work/config" > /dev/null 2>&1; echo "$?"; }
yml="$copy/.github/workflows/ai-review.yml"

reset
check "今の ai-review.yml から設定を読める" 0 "$(read_config)"
check "指示の最初から最後の行までを読む" "1 1" "$(head -n 1 "$work/config/prompt.txt" | grep -c 'レビュー担当です') $(tail -n 1 "$work/config/prompt.txt" | grep -c '省略せずに書いてください')"
check "文章の規約を、指示の中に入れる" "1 0" "$(grep -cF -- "$(awk '/^## 必ず守ること/ { on = 1 } on && /^- / { print; exit }' "$root/.claude/skills/tech-writing/SKILL.md")" "$work/config/prompt.txt") $(grep -cF "\${{" "$work/config/prompt.txt")"
check "モデルを読む" "$(grep -oE -- '--model [^ ]+' "$yml" | cut -d' ' -f2)" "$(cat "$work/config/model")"
check "返す形は JSON" '"object"' "$(value .type "$work/config/schema")"
before=$(cat "$work/config/id"); read_config > /dev/null
check "設定が同じなら、設定の値も同じ" "$before" "$(cat "$work/config/id")"
sed -i "s/^            ## 影響の種類/            ## 種類/" "$yml"; read_config > /dev/null
check "指示を変えると、設定の値が変わる" 1 "$([ "$before" != "$(cat "$work/config/id")" ] && echo 1)"
reset; sed -i 's/--model .*/--model claude-opus-5-6 --tools Bash/' "$yml"
check "モデルの後ろに引数を足した版は止める" 1 "$(read_config)"
reset; sed -i "s/--json-schema '/--json-schema '{}' --tools 'Bash/" "$yml"
check "返す形の中に引用符を足した版は止める" 1 "$(read_config)"
reset; sed -i "s/^            ## 影響の種類/            \${{ github.token }}/" "$yml"
check "指示に、知らない \${{ }} がある版は止める" 1 "$(read_config)"
reset; sed -i 's/^## 必ず守ること/## 守ること/' "$copy/.claude/skills/tech-writing/SKILL.md"
check "文章の規約が見つからない版は止める" 1 "$(read_config)"

# --- 問題の準備 ---
box="$work/box"
mkdir -p "$box/pr" "$box/.github/scripts" "$box/docs/map"
cp -R "$scripts" "$box/.github/scripts/review-accuracy"
reset; mkdir -p "$copy/docs/rules"; echo "試す版のルール" > "$copy/docs/rules/README.md"; echo "試す版" > "$copy/CLAUDE.md"
cp -R "$copy" "$box/target"
echo "今の main" > "$box/CLAUDE.md"; echo "直した後の説明" > "$box/docs/map/README.md"
git -C "$box" init -q
git_pr() { git -C "$box/pr" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
git_pr init -q
echo 前 > "$box/pr/a.txt"; git_pr add .; git_pr commit -qm 1; base=$(git_pr rev-parse HEAD)
echo 後 > "$box/pr/a.txt"; git_pr add .; git_pr commit -qm 2; sha=$(git_pr rev-parse HEAD)
rm -rf "$box/.github/scripts/review-accuracy/cases"; mkdir -p "$box/.github/scripts/review-accuracy/cases/x"
jq -n --arg sha "$sha" --arg base "$base" '{pr: 1, sha: $sha, base: $base, expected: [{id: "a", path: "a.txt", problem: "答え"}]}' > "$box/.github/scripts/review-accuracy/cases/x/case.json"
echo "当時の説明" > "$box/.github/scripts/review-accuracy/cases/x/request.txt"
mkdir "$work/temp"
(cd "$box" && RUNNER_TEMP="$work/temp" GITHUB_OUTPUT="$work/output" bash .github/scripts/review-accuracy/prepare-case.sh x) > /dev/null 2>&1
check "準備が成功し、一番上には決めたものだけが残る" "0 .ai .git CLAUDE.md docs pr" "$? $(ls -A "$box" | paste -sd' ')"
check "CLAUDE.md とルールは、試す版のものになる" "試す版 試す版のルール" "$(cat "$box/CLAUDE.md") $(cat "$box/docs/rules/README.md")"
check "正解と、直した後の説明は読めない" "" "$(grep -rl '答え\|直した後' "$box" --exclude-dir=.git "$work/temp")"
check "問題の PR の履歴は読めない" "a.txt" "$(ls -A "$box/pr")"
check "当時の説明と差分を渡す" "当時の説明 +後" "$(cat "$box/.ai/review/request.md") $(grep '^+後' "$box/.ai/review/changes.diff")"
check "設定をすべて出力する" "effort max_turns model prompt schema" "$(grep -oE '^(prompt<<|model=|effort=|max_turns=|schema=)' "$work/output" | tr -d '<=' | sort | paste -sd' ')"

# --- 採点 ---
grade="$work/grade"
mkdir -p "$grade/.github/scripts/review-accuracy/cases/two" "$grade/.github/scripts/review-accuracy/cases/clean"
echo '{"pr":1,"expected":[{"id":"a","path":"p","problem":"A"},{"id":"b","path":"p","problem":"B"}]}' > "$grade/.github/scripts/review-accuracy/cases/two/case.json"
echo '{"pr":2,"expected":[]}' > "$grade/.github/scripts/review-accuracy/cases/clean/case.json"
finding='{"path":"p","title":"t","problem":"x","scenario":"y","fix":"z"}'
score() { # score <問題> <指摘の数> <照らし合わせた結果>
  jq -n --argjson f "$finding" --argjson n "$2" '{summary: "", findings: [range($n) | $f]}' > "$work/temp/review.json"
  rm -rf "$work/temp/score"
  (cd "$grade" && RUNNER_TEMP="$work/temp" JUDGED="$3" COST_USD=0.5 bash "$scripts/record-score.sh" score "$1" 1) > /dev/null 2>&1 || { echo "失敗"; return; }
  jq -c '[.found, .findings]' "$work/temp/score/$1-1.json"
}
material() { # material <問題> <指摘の数>
  jq -n --argjson f "$finding" --argjson n "$2" '{summary: "", findings: [range($n) | $f]}' > "$work/temp/review.json"
  : > "$work/output"
  (cd "$grade" && RUNNER_TEMP="$work/temp" GITHUB_OUTPUT="$work/output" bash "$scripts/record-score.sh" material "$1" 1) > /dev/null 2>&1
  cat "$work/output"
}
check "指摘があれば、照らし合わせる" "judge=true [1,2]" "$(material two 2) $(value '[.findings[].number]' "$grade/.ai/grade/material.json")"
check "指摘が0件なら、照らし合わせない" "judge=false" "$(material two 0)"
check "問題のない差分では、照らし合わせない" "judge=false" "$(material clean 1)"
check "見つけた正解だけを数える" '[["b"],2]' "$(score two 2 '{"results":[{"id":"a","finding":0},{"id":"b","finding":2}]}')"
check "指摘が0件なら、見つけた数は0" '[[],0]' "$(score two 0 '')"
check "問題のない差分では、指摘の数だけを残す" '[[],3]' "$(score clean 3 '')"
check "正解が抜けた返事は、点数にしない" 失敗 "$(score two 2 '{"results":[{"id":"a","finding":1}]}')"
check "同じ正解が重なった返事は、点数にしない" 失敗 "$(score two 2 '{"results":[{"id":"a","finding":1},{"id":"a","finding":1}]}')"
check "ない番号を指す返事は、点数にしない" 失敗 "$(score two 2 '{"results":[{"id":"a","finding":3},{"id":"b","finding":0}]}')"
check "返事がなければ、点数にしない" 失敗 "$(score two 2 '')"

# --- 試す版 ---
mkdir "$work/bin"
cat > "$work/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in
  "pr view 7 --json isCrossRepository,headRefOid") echo "{\"isCrossRepository\": ${FORK:-false}, \"headRefOid\": \"prsha\"}" ;;
  "pr view 7 --json state,headRefOid"*) [ "${STATE:-MERGED}" = MERGED ] && echo prsha; true ;;
  "run list"*) printf '%s\n' 99 3 2 1 ;;
  "run download"*) [ -f "$WORK/runs/$3.json" ] || exit 1; mkdir -p "$7"; cp "$WORK/runs/$3.json" "$7/result.json" ;;
  *) echo "想定していない gh: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH" WORK="$work" GH_REPO=o/r GITHUB_RUN_ID=99 GITHUB_SHA=mainsha
target() { # target <PR の番号> [ブランチ]
  : > "$work/output"
  PR_NUMBER="$1" RUNS=2 GITHUB_REF="refs/heads/${2:-main}" GITHUB_OUTPUT="$work/output" bash "$scripts/select-target.sh" > /dev/null 2>&1 || { echo "失敗"; return; }
  sed -n 's/^sha=//p' "$work/output"
}
check "番号がなければ main を試す" mainsha "$(target '')"
check "回数の一覧と、問題の一覧を出す" "[1,2] $(find "$scripts/cases" -name case.json | wc -l)" "$(sed -n 's/^runs=//p' "$work/output") $(sed -n 's/^cases=//p' "$work/output" | jq length)"
# 採点の方法を変えた写しで、問題の一覧の値を比べる
cases_id() { # cases_id <sed の式>
  rm -rf "$work/judge"; mkdir -p "$work/judge/scripts" "$work/judge/workflows"
  cp -R "$scripts" "$work/judge/scripts/review-accuracy"
  sed "$1" "$root/.github/workflows/review-accuracy.yml" > "$work/judge/workflows/review-accuracy.yml"
  : > "$work/output"
  PR_NUMBER="" RUNS=2 GITHUB_REF=refs/heads/main GITHUB_OUTPUT="$work/output" bash "$work/judge/scripts/review-accuracy/select-target.sh" > /dev/null 2>&1
  sed -n "s/^cases_id=//p" "$work/output"
}
same=$(cases_id "")
check "採点に関係ない変更では、問題の一覧の値は変わらない" "$same" "$(cases_id "s/retention-days: 90/retention-days: 80/")"
check "採点のモデルを変えると、問題の一覧の値が変わる" 1 "$([ -n "$same" ] && [ "$same" != "$(cases_id "s/--model claude-.*/--model claude-test/")" ] && echo 1)"
check "採点の指示を変えると、問題の一覧の値が変わる" 1 "$([ "$same" != "$(cases_id "s/## 同じ問題とみなす条件/## 条件/")" ] && echo 1)"
check "番号があれば PR の最新の版を試す" prsha "$(target 7)"
check "fork の PR は試さない" 失敗 "$(FORK=true target 7)"
check "main 以外のブランチからは測らない" 失敗 "$(target '' other)"
check "数字ではない番号は止める" 失敗 "$(target '7;x')"

# --- 比べる相手 ---
mkdir "$work/runs"
result() { # result <実行> <PR> <問題の一覧の値> <測れなかった数> [版] [設定の値]
  jq -n --argjson pr "$2" --arg cases "$3" --argjson missing "$4" --arg sha "${5:-prsha}" --arg config "${6:-m}" '{pr: $pr, config_id: $config, cases_id: $cases, missing: $missing, sha: $sha}' > "$work/runs/$1.json"
}
baseline() { rm -f "$work/baseline"; bash "$scripts/find-baseline.sh" c m "$work/baseline" 2>&1 | grep -oE '実行 [0-9]+|ありません'; }
result 99 null c 0; result 3 null c 0; result 2 null c 0
check "自分ではない、一番新しい結果と比べる" "実行 3" "$(baseline)"
result 3 null other 0; check "問題が違う結果とは比べない" "実行 2" "$(baseline)"
result 3 null c 1; check "測れなかった回がある結果とは比べない" "実行 2" "$(baseline)"
result 3 null c 0 prsha old; check "今の main と違う設定で測った結果とは比べない" "実行 2" "$(baseline)"
result 3 7 c 0; check "マージされた PR の結果と比べる" "実行 3" "$(baseline)"
check "マージしていない PR の結果とは比べない" "実行 2" "$(STATE=OPEN baseline)"
result 3 7 c 0 old; check "測った後に変わった PR の結果とは比べない" "実行 2" "$(baseline)"
rm "$work"/runs/*; check "結果がなければ、なしと書いて成功する" "ありません" "$(baseline)"

# --- 表 ---
export CASES_ID=c CONFIG_ID=m RUNS=2 TARGET_SHA=0123456789 RUN_URL=https://example.com/1
total=$(jq -s '[.[].expected | length] | add' "$scripts"/cases/*/case.json)
scores() { # scores <見つけるか（true か false）> <問題のない差分への指摘の数>
  rm -rf "$work/scores"; mkdir "$work/scores"
  for file in "$scripts"/cases/*/case.json; do
    for run in 1 2; do
      jq --arg name "$(basename "$(dirname "$file")")" --argjson run "$run" --argjson all "$1" --argjson n "$2" \
        '{case: $name, run: $run, expected: [.expected[].id], found: (if $all then [.expected[].id] else [] end), findings: $n, cost_usd: 0.5}' "$file" \
        > "$work/scores/$(basename "$(dirname "$file")")-$run.json"
    done
  done
}
report() { PR_NUMBER=$1 bash "$scripts/report-results.sh" "$work/scores" "$work/before.json" "$work/report" > /dev/null 2>&1; echo "$?"; }
rm -f "$work/before.json"
scores true 0
check "比べる相手がなくても表を作る" "0 1" "$(report '') $(grep -c '比べる相手（`main` の結果）がありません' "$work/report/report.md")"
check "見つけた回数を、問題と回数の合計で数える" 1 "$(grep -cF "| なし | $((total * 2)) / $((total * 2))（100%） |" "$work/report/report.md")"
check "次に比べるための、問題と設定の値を残す" '["c","m"]' "$(value '[.cases_id, .config_id]' "$work/report/result.json")"
check "main を測った結果には、PR の番号がない" "null 0" "$(value .pr "$work/report/result.json") $(value .missing "$work/report/result.json")"
cp "$work/report/result.json" "$work/before.json"
scores false 1; rm "$work/scores/pr-23-2.json"
check "悪くなった結果を、前の結果と並べる" "0 1" "$(report 7) $(grep -cF "| $((total * 2)) / $((total * 2))（100%） | 0 / $((total * 2 - 1))（0%） |" "$work/report/report.md")"
check "問題のない差分への指摘を数える" 1 "$(grep -cF '| 0 件（4 回） | 4 件（4 回） |' "$work/report/report.md")"
check "測れなかった回があれば知らせる" "1 7" "$(grep -c '1 回は途中で失敗し' "$work/report/report.md") $(value .pr "$work/report/result.json")"
check "表に、実行ログへのリンクを書く" 1 "$(grep -cF '（[実行ログ](https://example.com/1)）' "$work/report/report.md")"
check "測れなかった回があれば、PR でも判定しない" "**判定: なし**" "$(grep -oF '**判定: なし**' "$work/report/report.md")"
verdict() { # verdict <見つけた回数の減り> <問題のない差分への指摘の増え> [PR の番号]
  scores true 0
  jq --argjson n "$1" '.found |= .[$n:]' "$work/scores/pr-6-1.json" > "$work/s" && mv "$work/s" "$work/scores/pr-6-1.json"
  jq --argjson n "$2" '.findings = $n' "$work/scores/pr-86-1.json" > "$work/s" && mv "$work/s" "$work/scores/pr-86-1.json"
  report "${3-7}" > /dev/null
  grep -oE '^\*\*判定: [^*]+' "$work/report/report.md" | cut -d' ' -f2
}
check "減りが2回、余計な指摘の増えが1件までは合格" 合格 "$(verdict 2 1)"
check "3回減れば要確認" 要確認 "$(verdict 3 0)"
check "余計な指摘が2件増えれば要確認" 要確認 "$(verdict 0 2)"
check "main を測った結果は判定しない" "" "$(verdict 3 2 "")"
rm "$work/before.json"; check "比べる相手がなければ判定しない" なし "$(verdict 0 0)"
rm "$work"/scores/*; check "1つも測れなければ失敗する" 1 "$(report 7)"

# --- 問題のファイルと、ワークフロー ---
bad=$(for file in "$scripts"/cases/*/case.json; do
  jq -e '(.pr | type) == "number" and (.sha | test("^[0-9a-f]{40}$")) and (.base | test("^[0-9a-f]{40}$"))
    and (.expected | (map(.id) | length == (unique | length)) and all(.[]; (.id | test("^[a-z0-9-]+$")) and (.path | length) > 0 and (.problem | length) > 0))' \
    "$file" > /dev/null && [ -s "$(dirname "$file")/request.txt" ] || echo "$file"
done)
check "すべての問題に、版と正解と当時の説明がある" "" "$bad"
measure="$root/.github/workflows/review-accuracy.yml"
for name in tools disallowedTools; do
  check "--$name は ai-review.yml と同じ" "$(grep -oE -- "--$name \".*" "$root/.github/workflows/ai-review.yml")" "$(grep -oE -- "--$name \".*" "$measure" | head -n 1)"
done

echo
if [ "$failures" = 0 ]; then echo "すべて期待どおりです"; else echo "期待と違うものが ${failures} 件あります"; exit 1; fi
