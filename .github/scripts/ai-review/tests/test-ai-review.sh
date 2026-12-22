#!/usr/bin/env bash
# ai-review/ のスクリプトを試す。
#
# 目的
#   実際の PR で試すと、Claude の利用枠を使い、PR にコメントが残る。
#   何も書き込まずに、対象の選び方とコメントの形が壊れていないかを数秒で確かめる。
#
# 全体の流れ
#
#   きっかけ: ci.yml の check ジョブ、または手元での実行
#     1. gh を偽のコマンドに置き換え、PR の情報とレビューの履歴を用意する
#     2. 場面ごとにスクリプトを動かし、期待する結果と比べる
#   結果: 1つでも期待と違えば、すべて試した後で終了コード 1 にする
#
# 使い方: bash .github/scripts/ai-review/tests/test-ai-review.sh
#
# 前提
#   - 一時フォルダの中だけで動き、GitHub には何も書き込まない
set -u

scripts=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
export GH_REPO=o/r REVIEWER="kakehashi-reviewer[bot]" MAX_REVIEWS=2 MANUAL_MARKER="<!-- ai-review: manual -->" PR_NUMBER=7 WORK="$work" RUNNER_TEMP="$work/tmp"
export GITHUB_OUTPUT="$work/output" GITHUB_SERVER_URL=https://github.com GITHUB_REPOSITORY=o/r GITHUB_RUN_ID=1
mkdir -p "$work/bin" "$work/tmp/handoff"
failures=0
# このファイル自体が検査に掛からないように、分けて書く
fake_token="ghp""_aaaaaaaaaaaaaaaaaaaaaaaa"

check() { # check <説明> <期待> <実際>
  if [ "$2" = "$3" ]; then echo "OK  $1"; else echo "NG  $1（期待: $2、実際: $3）"; failures=$((failures + 1)); fi
}

# 偽の gh。$WORK のファイルを応答として返し、書き込みの内容は $WORK/posted.json に残す
cat > "$work/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in
  "pr list"*) jq -s . "$WORK/pr.json" ;;
  "pr view"*--jq*) jq -r .headRefOid "$WORK/pr.json" ;;
  "pr view"*) cat "$WORK/pr.json" ;;
  "issue view"*) echo '{"number":5,"title":"依頼","body":"依頼の本文"}' ;;
  "api --method POST"*) while [ "$1" != --input ]; do shift; done; cp "$2" "$WORK/posted.json" ;;
  *"/files?"*) cat "$WORK/files.json" ;;
  *"/reviews?"*) cat "$WORK/reviews.json" ;;
  *"/issues/7/comments?"*) if [ -f "$WORK/issue-comments.json" ]; then cat "$WORK/issue-comments.json"; else echo "[]"; fi ;;
  *"/comments?"*) cat "$WORK/comments.json" ;;
  "api repos/o/r/pulls/7 --jq .commits") echo "$COMMITS" ;;
  *) echo "想定していない gh: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH"

pr() { # pr [変える項目（jq の式）]
  jq -n '{number: 7, state: "OPEN", headRefName: "feat/a", headRefOid: "new", baseRefName: "main", isCrossRepository: false, isDraft: false,
    author: {login: "app/kakehashi-ai"}, title: "題", body: "本文", closingIssuesReferences: [{number: 5}]}' | jq "${1:-.}" > "$work/pr.json"
}
reviews() { # reviews <レビュー役が見た版...>。「版:manual」は手動の実行のレビュー、「版:quoted」は本文の途中に MANUAL_MARKER の HTML コメントを書き写したレビュー
  printf '%s\n' "$@" | jq -R 'select(. != "") | split(":") | {user: {login: "kakehashi-reviewer[bot]"}, commit_id: .[0],
    body: ("本文" + (if .[1] == "manual" then "\n" + env.MANUAL_MARKER elif .[1] == "quoted" then "\n" + env.MANUAL_MARKER + "\n見た結果です" else "" end))}' | jq -s '. + [{user: {login: "owner"}, commit_id: "new"}]' > "$work/reviews.json"
}

echo "--- レビューする PR を選ぶ"
selected() { # selected <説明> <期待する出力（空白区切り）> [きっかけ]
  : > "$GITHUB_OUTPUT"
  COMMITS="${COMMITS:-3}" HEAD_BRANCH=feat/a HEAD_SHA=new GITHUB_EVENT_NAME="${3:-workflow_run}" bash "$scripts/select-pr.sh" > "$work/out" 2>&1
  check "$1" "0 $2" "$? $(paste -sd' ' "$GITHUB_OUTPUT")"
}
go() { echo "go=true pr=7 sha=new round=$1 total=${3:-$1} model=${2:-opus}"; } # go <自動の何回目か> [モデル] [通しの何回目か]
files() { printf '%s\n' "$@" | jq -R '{filename: .}' | jq -s . > "$work/files.json"; }
files src/a.kt
pr; reviews; selected "初めての PR はレビューする" "$(go 1)"
reviews old; selected "新しい版は、2回目のレビューをする" "$(go 2)"
reviews new; selected "同じ版は、もう一度見ない" go=false
reviews a b; selected "上限に達したら見ない" go=false
selected "手動なら、上限を超えても見る" "$(go 3)" workflow_dispatch
reviews a b:manual; selected "手動の実行のレビューは、自動の回数に数えない" "$(go 2 opus 3)"
selected "手動の実行では、通しの番号に、自動と手動の両方を数える" "$(go 2 opus 3)" workflow_dispatch
reviews a b:quoted; selected "本文の途中に MANUAL_MARKER があるだけなら、自動の回数に数える" go=false
reviews new:manual; selected "手動の実行で見た版も、自動ではもう一度見ない" go=false
reviews; pr '.headRefOid = "newer"'; selected "CI の後に push があれば見ない" go=false
pr '.isDraft = true'; selected "下書きは見ない" go=false
pr '.baseRefName = "other"'; selected "main 向けでなければ見ない" go=false
pr '.isCrossRepository = true'; selected "fork の PR は見ない" go=false
selected "手動でも、fork の PR は見ない" go=false workflow_dispatch
pr '.author.login = "app/dependabot"'; selected "Dependabot の PR は見ない" go=false
pr '.state = "MERGED"'; selected "手動でも、閉じた PR は見ない" go=false workflow_dispatch
pr '.headRefName = "ai/issue-5-1"'; : > "$GITHUB_OUTPUT"; COMMITS=1 HEAD_BRANCH=feat/a HEAD_SHA=new GITHUB_EVENT_NAME=workflow_run bash "$scripts/select-pr.sh" > /dev/null 2>&1
check "自動実装が作ったばかりの PR は見ない" "0 go=false pr=7 notice<<NOTICE_END" "$? $(head -n 3 "$GITHUB_OUTPUT" | paste -sd' ')"
check "自動実装が作ったばかりの PR では、PR に書く理由と、確かめた版と実行ログを出す" "1/1/NOTICE_END" "$(grep -c '別の Claude によるレビュー' "$GITHUB_OUTPUT")/$(grep -cF '確かめた版: `new`（[実行ログ](https://github.com/o/r/actions/runs/1)）' "$GITHUB_OUTPUT")/$(tail -n 1 "$GITHUB_OUTPUT")"
COMMITS=2 selected "自動実装の PR も、直した後は見る" "$(go 1)"

pr; reviews
files docs/a.md src/README.md README.md; selected "文書だけなら sonnet で見る" "$(go 1 sonnet)"
for file in src/a.kt .github/workflows/ci.yml docs/a.sh CLAUDE.md .claude/skills/README.md docs/rules/workflow.md docs/rules/README.md mise.toml; do files docs/a.md "$file"; selected "文書のほかに $file があれば opus で見る" "$(go 1 opus)"; done
echo '[{"filename":"docs/a.md","previous_filename":"src/a.kt"}]' > "$work/files.json"; selected "コードを文書に変えたときは opus で見る" "$(go 1 opus)"
echo '[]' > "$work/files.json"; selected "変更されたファイルが分からなければ opus で見る" "$(go 1 opus)"

echo "--- 材料を集める"
export GITHUB_EVENT_NAME=workflow_run
mkdir "$work/repo" && cd "$work/repo" || exit 1
git init -q -b main pr
git -C pr remote add origin "$work/none"
printf 'a\nb\nc\n' > pr/日本語.txt; echo x > pr/removed.txt
git -C pr add -A; git -C pr commit -qm base; git -C pr update-ref refs/remotes/origin/main HEAD
printf 'a\nB\nc\nd\n' > pr/日本語.txt; git -C pr rm -q removed.txt; git -C pr commit -qam first; first=$(git -C pr rev-parse HEAD)
echo e >> pr/日本語.txt; git -C pr commit -qam second; second=$(git -C pr rev-parse HEAD)
pr; reviews; echo '[]' > "$work/comments.json"
HEAD_SHA="$second" bash "$scripts/collect-pr.sh" > /dev/null 2>&1
check "初回: 成功し、前回の材料は作らない" "0/changes.diff request.md" "$?/$(cd .ai/review && echo *)"
check "依頼に、閉じる Issue の本文も含む" 1 "$(grep -c 依頼の本文 .ai/review/request.md)"
check "差分に、日本語のファイル名と削除を含む" 2 "$(grep -cE '^\+\+\+ (b/日本語.txt|/dev/null)' .ai/review/changes.diff)"
# o は GH_REPO の持ち主。持ち主の頼みだけを依頼に含める
echo '[{"user":{"login":"o"},"body":"1行を足して"},{"user":{"login":"o"},"body":"Claude Code からの返信です。足しました"},{"user":{"login":"x"},"body":"ほかの人の頼み"}]' > "$work/issue-comments.json"
echo '[{"id":3,"path":"a","line":1,"user":{"login":"o"},"body":"ここも直して"}]' > "$work/comments.json"
jq '. + [{"user":{"login":"o"},"body":"本文で頼む"},{"user":{"login":"x"},"body":"ほかの人の本文"}]' "$work/reviews.json" > "$work/r.json" && mv "$work/r.json" "$work/reviews.json"
rm -r .ai; HEAD_SHA="$second" bash "$scripts/collect-pr.sh" > /dev/null 2>&1
check "持ち主が会話欄と行へのコメントで頼んだことを、依頼に含める" "2/1" "$(grep -cE '^(1行を足して|ここも直して)$' .ai/review/request.md)/$(grep -c '^## a:1$' .ai/review/request.md)"
check "ほかの人の頼みと、Claude の返信は含めない" 0 "$(grep -cE 'ほかの人の頼み|足しました|ほかの人の本文' .ai/review/request.md)"
check "持ち主がレビューの本文で頼んだことも、依頼に含める" "1/1" "$(grep -c '^本文で頼む$' .ai/review/request.md)/$(grep -c '^## レビューの本文$' .ai/review/request.md)"
reviews
rm -f "$work/issue-comments.json"; echo '[]' > "$work/comments.json"; rm -r .ai; HEAD_SHA="$second" bash "$scripts/collect-pr.sh" > /dev/null 2>&1
check "頼みがなければ、見出しも書かない" 0 "$(grep -c "持ち主がこの PR で頼んだこと" .ai/review/request.md)"
reviews "$first"
echo '[{"id":1,"path":"a","line":2,"user":{"login":"r"},"body":"前の指摘"},{"id":2,"in_reply_to_id":1,"path":"a","user":{"login":"i"},"body":"直しました"}]' > "$work/comments.json"
HEAD_SHA="$second" bash "$scripts/collect-pr.sh" > /dev/null 2>&1
check "2回目: 前回の後の差分だけを書く" "+e" "$(grep '^+[^+]' .ai/review/since-last-review.diff)"
check "2回目: 前の指摘と返信を書く" 2 "$(grep -cE '前の指摘|直しました' .ai/review/previous.md)"
rm -r .ai
GITHUB_EVENT_NAME=workflow_dispatch HEAD_SHA="$second" bash "$scripts/collect-pr.sh" > /dev/null 2>&1
check "手動: 前の指摘は渡し、前回の後の差分は渡さない" "0/changes.diff previous.md request.md" "$?/$(cd .ai/review && echo *)"
rm -r .ai; mv "$work/comments.json" "$work/c.bak"; echo "[]" > "$work/comments.json"
HEAD_SHA="$second" bash "$scripts/collect-pr.sh" > /dev/null 2>&1
check "前の指摘が0件だったことを伝える" 1 "$(grep -c 指摘がありませんでした .ai/review/previous.md)"
mv "$work/c.bak" "$work/comments.json"
rm -r .ai; reviews 0000000000000000000000000000000000000000
HEAD_SHA="$second" bash "$scripts/collect-pr.sh" > /dev/null 2>&1
check "前の版が残っていなくても続ける" "0/なし" "$?/$([ -e .ai/review/since-last-review.diff ] && echo あり || echo なし)"

echo "--- コメントを書く"
finding() { # finding <行> [問題] [影響の種類]
  jq -n --argjson line "$1" --arg body "${2:-本文}" --arg impact "${3:-主な機能の停止}" \
    '{path: "日本語.txt", line: $line, impact: $impact, title: "題\($line)", problem: $body, scenario: "場面", fix: "直す", targets: ["a.txt: 変える", "b.txt: 試す"], done: ["0 になる"]}'
}
post() { # post <説明> <期待する終了コード> : 標準入力の指摘を書き込む
  jq -s '{summary: "まとめ", findings: .}' > "$work/tmp/handoff/review.json"
  rm -f "$work/posted.json"
  local round="${ROUND:-1}"
  HEAD_SHA=new ROUND="$round" TOTAL="${TOTAL:-$round}" MANUAL="${MANUAL:-false}" bash "$scripts/post-review.sh" > "$work/out" 2>&1
  check "$1" "$2" "$?"
}
posted() { jq -r "$1" "$work/posted.json" 2> /dev/null || echo なし; }
pr
{ finding 2; finding 3; finding 99; } | post "差分にある行とない行が混ざっていても書き込む" 0
check "差分にある行だけを、行へのコメントにする" "2,3" "$(posted '[.comments[].line] | map(tostring) | join(",")')"
check "差分にない行への指摘は、本文に書く" true "$(posted '.body | contains("日本語.txt:99")')"
check "承認ではなく、コメントとして書く" "COMMENT/new" "$(posted '.event + "/" + .commit_id')"
check "1回目には、終わりの案内を書かない" false "$(posted '.body | contains("これで終わりです")')"
{ finding 3 x ルール違反; finding 2 x 条件付きの誤動作; finding 3 x 確認のすり抜け; } | post "重大度が混ざっていても書き込む" 0
check "重大度の高い順に並べ、見出しに書く" "### High（高）: 題3,### Medium（中）: 題2,### Low（低）: 題3" "$(posted '[.comments[].body | split("\n")[0]] | join(",")')"
check "まとめに、重大度ごとの件数を書く" "| High（高） | 1 | 題3 |,| Medium（中） | 1 | 題2 |,| Low（低） | 1 | 題3 |" "$(posted .body | grep -E '^\| (High|Medium|Low)' | paste -sd,)"
check "変える場所と完了の条件を、直す AI 向けに書く" "- a.txt: 変える,- b.txt: 試す,- 0 になる" "$(posted '.comments[0].body' | grep '^- ' | paste -sd,)"
finding 2 x 知らない種類 | post "決めていない影響の種類があれば止める" 5
enum=$(sed -n 's/.*"impact":{"enum":\(\[[^]]*\]\).*/\1/p' "$scripts/../../workflows/ai-review.yml")
for impact in $(jq -r '.[]' <<< "$enum"); do finding 2 x "$impact"; done | post "ワークフローの「影響の種類」をすべて扱える" 0
check "種類は10個で、High が4、Medium が4、Low が2" "10/4,4,2" "$(jq length <<< "$enum")/$(posted .body | sed -nE 's/^\| (High|Medium|Low)[^|]*\| ([0-9]+) .*/\2/p' | paste -sd,)"
missing=$(while IFS= read -r impact; do grep -qF "| $impact |" "$scripts/../../../docs/workflows/ai-review.md" || echo "$impact"; done < <(jq -r '.[]' <<< "$enum"))
check "説明の表にも、すべての種類がある" "" "$missing"
: | ROUND=2 TOTAL=3 post "指摘がなくても書き込む" 0
check "自動のレビューの見出しにも、手動を含めた通しの番号を書く" "## AI レビュー（3回目）: 指摘なし" "$(posted '.body | split("\n")[0]')"
check "指摘なしと、自動レビューの終わりを知らせる" true "$(posted '.body | contains("指摘なし") and contains("これで終わりです")')"
: | ROUND=2 TOTAL=3 MANUAL=true post "手動の実行の結果を書き込む" 0
check "通しの番号と、手動の実行と分かる見出しと MANUAL_MARKER を書き、終わりの案内は書かない" "## AI レビュー（3回目、手動の実行）: 指摘なし/true/false" "$(posted '(.body | split("\n")[0]) + "/" + (.body | contains(env.MANUAL_MARKER) | tostring) + "/" + (.body | contains("これで終わりです") | tostring)')"
for i in $(seq 12); do finding 2 "$i"; done | post "12件" 0
check "10件で止め、残りがあることを知らせる" "10/true" "$(posted '(.comments | length | tostring) + "/" + (.body | contains("10件を超えた") | tostring)')"
finding 2 '@someone が actions/checkout@v7 を使う' | post "@ を含む指摘" 0
check "人への通知だけを止め、版の書き方は変えない" "true/true" "$(posted '.comments[0].body | (contains("@someone") | not | tostring) + "/" + (contains("checkout@v7") | tostring)')"
finding 2 "$fake_token" | post "トークンの形があれば止める" 1
check "止めたときは、何も書き込まない" なし "$([ -e "$work/posted.json" ] && echo あり || echo なし)"
pr '.headRefOid = "newer"'; finding 2 | post "新しい push があれば、書かずに終わる" 0
check "古い版の指摘は書き込まない" なし "$([ -e "$work/posted.json" ] && echo あり || echo なし)"

echo
if [ "$failures" -eq 0 ]; then echo "すべて期待どおり"; else echo "${failures}件が期待と違う"; exit 1; fi
