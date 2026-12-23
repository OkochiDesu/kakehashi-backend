#!/usr/bin/env bash
# 人間の確認が要るかどうかの判定（pr-impact/）を試す。
#
# 目的
#   判定を間違えると、将来、人間が見るべき PR が見られないままマージされる。条件ごとに、正しく判定することを確かめる。
#
# 全体の流れ
#
#   きっかけ: ci.yml の check ジョブ、または手元での実行
#     1. 偽の gh を用意し、PR、変えたファイル、レビュー、コメントを、一時フォルダのファイルで返す
#     2. 場面ごとにファイルを変えてスクリプトを動かし、選んだファイルと、ラベルの付け外しを期待と比べる
#     3. pr-ready.yml と ai-review.yml の設定、レビューの見出しの書き方が、判定と合っているかを確かめる
#   結果: 1つでも期待と違えば、すべて試した後で終了コード 1 にする
#
# 使い方: bash .github/scripts/pr-impact/tests/test-pr-impact.sh
set -u

scripts=$(cd "$(dirname "$0")/.." && pwd)
workflows="$scripts/../../workflows"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"
export GH_REPO=o/r READY_LABEL=PR_確認待ち SKIP_LABEL=PR_影響小 NEEDED_LABEL=PR_要確認 REVIEWER="kakehashi-reviewer[bot]" MAX_REVIEWS=2 WORK="$work"
failures=0

check() { # check <説明> <期待> <実際>
  if [ "$2" = "$3" ]; then echo "OK  $1"; else echo "NG  $1（期待: $2、実際: $3）"; failures=$((failures + 1)); fi
}

cat > "$work/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in
  "pr list"*) cat "$WORK/prs.json" ;;
  *"/pulls/7/files?"*) [ -n "${FAIL_READ:-}" ] && exit 1; cat "$WORK/files.json" ;;
  "api repos/o/r/pulls/7 --jq .changed_files") echo "${TOTAL:-$(jq length "$WORK/files.json")}" ;;
  *"/pulls/7/reviews?"*) cat "$WORK/reviews.json" ;;
  *"/issues/7/comments?"*) cat "$WORK/comments.json" ;;
  *"/pulls/7/comments?"*) cat "$WORK/threads.json" ;;
  "pr edit"*) [ -n "${FAIL_EDIT:-}" ] && exit 1; echo "${*:4}" >> "$WORK/log" ;;
  *) echo "想定していない gh: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH"

files() { # files <状態:パス...>
  printf '%s\n' "$@" | jq -R 'capture("^(?<status>[a-z]+):(?<filename>.*)$")' | jq -s . > "$work/files.json"
}
listed() { bash "$scripts/list-files-to-review.sh" 7 2> /dev/null | paste -sd' '; }

echo "--- 人間が確かめるファイル"
files modified:docs/TODO.md added:docs/notes/a.md modified:README.md modified:SECURITY.md added:src/test/kotlin/ATests.kt
check "文書の追加と変更、テストの追加は任せる" "" "$(listed)"
for file in modified:docs/rules/testing.md added:docs/adr/infra-9999-a.md added:docs/CLAUDE.md modified:docs/map/extra.json removed:docs/TODO.md renamed:docs/notes/a.md \
  modified:src/test/kotlin/ATests.kt removed:src/test/kotlin/ATests.kt added:src/test/resources/application.properties \
  added:src/main/kotlin/A.kt added:src/main/docs/a.md modified:build.gradle.kts modified:.github/labels.yml modified:.github/README.md modified:CLAUDE.md added:x/README.md; do
  files modified:docs/TODO.md "$file"
  check "人間が確かめる: $file" "${file#*:}" "$(listed)"
done
files modified:docs/TODO.md; TOTAL=2 bash "$scripts/list-files-to-review.sh" 7 > /dev/null 2>&1; check "一部のファイルしか読み取れなければ、失敗する" 1 "$?"

echo "--- 判定"
pr() { # pr [変える項目（jq の式）]
  jq -n '[{number: 7, author: {login: "app/kakehashi-ai"}, headRefOid: "new", isCrossRepository: false, labels: [{name: "PR_確認待ち"}]}]' | jq "${1:-.}" > "$work/prs.json"
}
reviews() { # reviews <版:指摘の数...> : 前から順に送ったもの
  printf '%s\n' "$@" | jq -R 'select(. != "") | split(":")' | jq -s 'to_entries | map({user: {login: "kakehashi-reviewer[bot]", type: "Bot"}, commit_id: .value[0], submitted_at: "2026-01-01T00:00:0\(.key)Z",
    body: "## AI レビュー（\(.key + 1)回目）: \(if .value[1] == "0" then "指摘なし" else "指摘 \(.value[1])件" end)\n\n本文に「指摘なし」と書いてあっても見ない"})' > "$work/reviews.json"
}
comment() { # comment <ファイル> <書いた人> <種類> <本文>
  jq -n --arg login "$2" --arg type "$3" --arg body "$4" '[{user: {login: $login, type: $type}, body: $body}]' > "$work/$1.json"
}
reset() { pr; files modified:docs/TODO.md; reviews new:0; echo '[]' > "$work/comments.json"; echo '[]' > "$work/threads.json"; }
judged() { # judged <説明> <期待するラベルの操作> [期待する終了コード]
  : > "$work/log"
  bash "$scripts/update-impact-label.sh" > "$work/out" 2>&1
  check "$1" "${3:-0}/$2" "$?/$(paste -sd' ' "$work/log")"
}
reset; judged "任せてよいファイルだけで、指摘がなければ確認不要" "--add-label PR_影響小"
reviews old:2 new:0; judged "1回目の指摘を直し、2回目で指摘がなければ確認不要" "--add-label PR_影響小"
reviews old:2 new:1; judged "2回目にも指摘があれば要確認" "--add-label PR_要確認"
reviews a:2 b:1 new:0; judged "3回目で指摘がなくなっても要確認" "--add-label PR_要確認"
reviews old:0; judged "今の版をレビューしていなければ要確認" "--add-label PR_要確認"
reviews; judged "レビューが1回もなければ要確認" "--add-label PR_要確認"
reset; files modified:docs/TODO.md modified:src/main/A.kt; judged "人間が確かめるファイルがあれば要確認" "--add-label PR_要確認"
reset; pr '.[0].author.login = "o"'; judged "人間が作った PR は要確認" "--add-label PR_要確認"
pr '.[0].author.login = "app/dependabot"'; judged "Dependabot の PR は要確認" "--add-label PR_要確認"
reset; comment comments o User "ここは?"; judged "会話欄に人間のコメントがあれば要確認" "--add-label PR_要確認"
reset; comment threads o User "直して"; judged "行に人間のコメントがあれば要確認" "--add-label PR_要確認"
reset; comment comments o User "Claude Code からの返信です。直しました"; judged "人間のアカウントで投稿した Claude の返信は、人間のコメントに数えない" "--add-label PR_影響小"
reset; comment comments kakehashi-ai[bot] Bot "対応しました"; judged "bot のコメントは、人間のコメントに数えない" "--add-label PR_影響小"

echo "--- 付け外し"
reset; pr '.[0].labels += [{name: "PR_影響小"}]'; judged "判定が同じなら何もしない" ""
reviews new:1; judged "判定が変わったら、前のラベルを先に外す" "--remove-label PR_影響小 --add-label PR_要確認"
reset; pr '.[0].labels = [{name: "PR_影響小"}]'; judged "確認待ちでなくなったら、判定も外す" "--remove-label PR_影響小"
pr '.[0].labels = []'; judged "確認待ちになるまでは判定しない" ""
reset; pr '.[0].isCrossRepository = true'; judged "fork の PR は調べない" ""
reset; pr '.[0].labels += [{name: "PR_影響小"}]'; FAIL_READ=1 judged "読み取れなければ、確認不要のままにしない" "--remove-label PR_影響小 --add-label PR_要確認" 1
reset; FAIL_EDIT=1 judged "ラベルを付けられなければ失敗する" "" 1

echo "--- ほかのファイルとの食い違い"
for name in REVIEWER MAX_REVIEWS; do
  check "$name が ai-review.yml と同じ" "$(grep -m1 -E "^ +${name}:" "$workflows/ai-review.yml" | sed 's/^ *//')" "$(grep -E "^ +${name}:" "$workflows/pr-ready.yml" | sed 's/^ *//' | sort -u)"
done
check "レビューの見出しの書き方が、判定と同じ" 2 "$(grep -cE '"## AI レビュー（|then "指摘なし"' "$scripts/../ai-review/post-review.sh")"

if [ "$failures" -eq 0 ]; then echo "すべて期待どおり"; else echo "${failures}件が期待と違う"; exit 1; fi
