#!/usr/bin/env bash
# ai-resolve-conflict/ のスクリプトと、ai-resolve-conflict.yml の中の検査を試す。
#
# 目的
#   実際の PR で試すと、Claude の利用枠を使い、push やコメントが残る。
#   何も書き込まずに、PR の選び方、ラベルの付け外し、push の前の検査が壊れていないかを数秒で確かめる。
#
# 全体の流れ
#
#   きっかけ: ci.yml の check ジョブ、または手元での実行
#     1. gh を偽のコマンドに置き換え、一時フォルダに、main と競合するブランチを持つリポジトリを作る
#     2. 場面ごとにスクリプトを動かし、期待する結果と比べる
#     3. ワークフローとスクリプトの間で、同じでなければならない部分を比べる
#   結果: 1つでも期待と違えば、すべて試した後で終了コード 1 にする
#
# 使い方: bash .github/scripts/ai-resolve-conflict/tests/test-ai-resolve-conflict.sh
#
# 前提
#   - 一時フォルダの中だけで動き、GitHub には何も書き込まない
set -u

scripts=$(cd "$(dirname "$0")/.." && pwd)
workflows="$scripts/../../workflows"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
export GH_REPO=owner/r GITHUB_REPOSITORY_OWNER=owner LABEL=PR_競合あり WORK="$work" RUNNER_TEMP="$work/tmp" GITHUB_OUTPUT="$work/output"
export GITHUB_SERVER_URL=https://github.com GITHUB_RUN_ID=1 MERGEABLE_TRIES=3 MERGEABLE_WAIT=0
mkdir -p "$work/bin" "$work/tmp"
failures=0
# このファイル自体が検査に掛からないように、分けて書く
fake_token="ghp""_aaaaaaaaaaaaaaaaaaaaaaaa"

check() { # check <説明> <期待> <実際>
  if [ "$2" = "$3" ]; then echo "OK  $1"; else echo "NG  $1（期待: $2、実際: $3）"; failures=$((failures + 1)); fi
}

# 偽の gh。$WORK のファイルを応答として返し、書き込みの内容は $WORK/log に残す。
# $WORK/unknown に数を書くと、その回数だけ、競合しているかを UNKNOWN で返す。
# 版ごとの CI を始めた人は $WORK/pusher-<版> に書く（なければ持ち主。中身が空なら CI がない）
cat > "$work/bin/gh" <<'GH'
#!/usr/bin/env bash
prs() {
  local n=0
  [ -f "$WORK/unknown" ] && n=$(cat "$WORK/unknown")
  if [ "$n" -gt 0 ]; then echo $((n - 1)) > "$WORK/unknown"; jq 'map(.mergeable = "UNKNOWN")' "$WORK/prs.json"; else cat "$WORK/prs.json"; fi
}
case "$*" in
  "pr list"*) echo "$*" >> "$WORK/queries"; prs ;;
  "pr view "*" --json number,"*) echo "$*" >> "$WORK/queries"; prs | jq '.[0]' ;;
  "pr view"*headRefOid*) cat "$WORK/head" ;;
  "pr view"*labels*) cat "$WORK/labels" ;;
  "api repos/owner/r/commits/main --jq .sha") echo mainsha ;;
  *"/actions/runs?head_sha="*)
    sha=$(sed -E 's#.*head_sha=([^&]+).*#\1#' <<< "$*")
    if [ -f "$WORK/pusher-$sha" ]; then cat "$WORK/pusher-$sha"; else echo owner; fi ;;
  *"/files?"*) cat "$WORK/files-$(sed -E 's#.*/pulls/([0-9]+)/files.*#\1#' <<< "$*").json" ;;
  "pr comment"*) { echo ">>> pr comment $2"; cat "${@: -1}"; } >> "$WORK/log" ;;
  "pr edit"*) echo ">>> $*" >> "$WORK/log" ;;
  *) echo "想定していない gh: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH"
has() { if grep -qF -- "$1" "$work/log"; then echo あり; else echo なし; fi; }

echo "--- 競合している PR の選び方"
# pr <番号> <競合> <作った人> [ラベル]: PR を1つ足す
pr() {
  jq --argjson n "$1" --arg m "$2" --arg a "$3" --arg l "${4:-}" '. + [{number: $n, state: "OPEN", baseRefName: "main", headRefName: "ai/b\($n)",
    headRefOid: "sha\($n)", isCrossRepository: false, author: {login: $a}, mergeable: $m, labels: (if $l == "" then [] else [{name: $l}] end)}]' \
    "$work/prs.json" > "$work/p.json" && mv "$work/p.json" "$work/prs.json"
  echo '[{"filename": "src/a.kt"}]' > "$work/files-$1.json"
}
scan() { # scan <説明> <イベント> <期待する終了コード>
  : > "$work/log"; : > "$work/output"; : > "$work/queries"
  GITHUB_EVENT_NAME="$2" bash "$scripts/scan-conflicts.sh" > "$work/out" 2>&1
  check "$1" "$3" "$?"
}
selected() { sed -n 's/^resolve=//p' "$work/output" | jq -c 'map(.pr)'; }
reset() { echo '[]' > "$work/prs.json"; rm -f "$work/unknown"; }

reset
pr 1 CONFLICTING app/kakehashi-ai
pr 2 CONFLICTING app/kakehashi-ai; echo '[{"filename": ".github/workflows/ci.yml"}]' > "$work/files-2.json"
pr 3 CONFLICTING someone
pr 4 CONFLICTING app/dependabot
pr 5 CONFLICTING app/kakehashi-ai PR_競合あり
pr 6 MERGEABLE app/kakehashi-ai PR_競合あり
pr 7 MERGEABLE someone
pr 8 CONFLICTING someone PR_競合あり
pr 9 CONFLICTING app/kakehashi-ai; echo '[{"filename": "docs/a.md", "previous_filename": "CLAUDE.md"}]' > "$work/files-9.json"
scan "main への push で、開いている PR をすべて調べる" push 0
check "AI が作り、設定を変えない PR だけを解消させる" "[1]" "$(selected)"
check "解消させる PR の版とブランチと列と、main の版を渡す" '{"pr":1,"sha":"sha1","branch":"ai/b1","lane":"claude-0"}/mainsha' \
  "$(sed -n 's/^resolve=//p' "$work/output" | jq -c '.[0]')/$(sed -n 's/^main=//p' "$work/output")"
check "設定を変える PR には、ラベルを付けて理由を書く" "あり/あり" "$(has ">>> pr edit 2 --add-label PR_競合あり")/$(has "設定（")"
check "名前を変えて設定のファイルから外した PR も、設定を変える PR とみなす" あり "$(has ">>> pr edit 9 --add-label PR_競合あり")"
check "人間が作った PR には、ラベルを付けて理由を書く" "あり/あり" "$(has ">>> pr edit 3 --add-label PR_競合あり")/$(has "kakehashi-ai[bot] が作った PR ではないため")"
check "Dependabot の PR には何もしない" なし "$(has "pr edit 4")"
check "ラベルが付いている PR には、もう一度知らせない" "なし/なし" "$(has "pr edit 8")/$(has "pr comment 8")"
check "競合が解消した PR から、ラベルを外す" あり "$(has ">>> pr edit 6 --remove-label PR_競合あり")"
check "競合していない、ラベルのない PR は変えない" なし "$(has "pr edit 7")"
check "前に解消できなかった AI の PR は、自動ではやり直さない" なし "$(has "pr edit 5")"
check "知らせるコメントに、ラベルが外れる条件を書く" 3 "$(grep -c "ラベル「PR_競合あり」は自動で外れます" "$work/log")"

reset; pr 5 CONFLICTING app/kakehashi-ai PR_競合あり
PR_NUMBER=5 scan "手動の実行では、指定した PR だけを調べる" workflow_dispatch 0
check "手動の実行では、前に解消できなかった PR も解消させる" "[5]" "$(selected)"
check "手動の実行では、番号で PR を読む" 1 "$(grep -c "^pr view 5 " "$work/queries")"

reset; pr 1 CONFLICTING app/kakehashi-ai
HEAD_BRANCH=ai/b1 scan "CI の開始では、そのブランチの PR だけを調べる" workflow_run 0
check "ブランチで PR を探す" 1 "$(grep -c -- "--head ai/b1" "$work/queries")"

reset; pr 1 CONFLICTING app/kakehashi-ai; echo 2 > "$work/unknown"
scan "GitHub が計算し終えていなければ、待って集め直す" push 0
check "計算し終えたら、その結果を使う" "3/[1]" "$(wc -l < "$work/queries" | tr -d ' ')/$(selected)"
echo 5 > "$work/unknown"
scan "上限まで集め直しても分からなければ、何もせずに終わる" push 0
check "上限の回数だけ集め、何も選ばない" "3/[]/" "$(wc -l < "$work/queries" | tr -d ' ')/$(selected)/$(cat "$work/log")"

reset; pr 1 CONFLICTING app/kakehashi-ai; pr 2 CONFLICTING app/kakehashi-ai; pr 3 CONFLICTING app/kakehashi-ai
echo "kakehashi-ai[bot]" > "$work/pusher-sha1"; echo someone > "$work/pusher-sha2"; : > "$work/pusher-sha3"
scan "今の版の CI を始めた人を確かめる" push 0
check "持ち主か kakehashi-ai[bot] が push した版だけを解消させる" "[1]" "$(selected)"
check "ほかの人が push した版には、ラベルを付けて理由を書く" "あり/あり" "$(has ">>> pr edit 2 --add-label PR_競合あり")/$(has "リポジトリの持ち主か kakehashi-ai[bot] ではないため")"
check "CI がまだない版には何もしない（CI の開始で調べ直す）" なし "$(has "pr edit 3")"
rm -f "$work"/pusher-*

echo "--- push と知らせ"
git init -q --bare "$work/origin.git"; git init -q -b main "$work/repo"; cd "$work/repo" || exit 1
git remote add origin "$work/origin.git"; git -C "$work/origin.git" config uploadpack.allowAnySHA1InWant true
mkdir .github; printf '1\n2\n3\n' > a.txt; echo x > .github/x; git add -A; git commit -qm init
git switch -qc ai/b7; printf '1\nPR\n3\n' > a.txt; git commit -qam pr; HEAD_SHA=$(git rev-parse HEAD)
git switch -q main; printf '1\nmain\n3\n' > a.txt; echo y > .github/x; git commit -qam main; MAIN_SHA=$(git rev-parse HEAD)
git push -q origin main
export HEAD_SHA MAIN_SHA PR_NUMBER=7 HEAD_BRANCH=ai/b7
handoff="$work/tmp/handoff"
# make_patch <名前> <a.txt の中身> [.github/x の中身]: PR の版に main を取り込み、競合をその中身で解消した結果を作る
make_patch() {
  git switch -q --detach "$HEAD_SHA"
  git merge -q --no-commit "$MAIN_SHA" > /dev/null 2>&1
  printf '%b' "$2" > a.txt
  [ -z "${3:-}" ] || echo "$3" > .github/x
  git add -A; git diff --cached --binary "$HEAD_SHA" > "$work/$1.patch"
  git merge --abort; git switch -q main
}
make_patch good '1\nPR\nmain\n3\n'
make_patch markers '1\n<<<<<<< HEAD\nPR\n=======\nmain\n>>>>>>> main\n3\n'
make_patch config '1\nPR\nmain\n3\n' z
result() { # result [変える項目（jq の式）]
  mkdir -p "$handoff"; echo a.txt > "$handoff/conflicts.txt"
  jq -n '{resolved: true, summary: "@someone 両方の行を残した"}' | jq "${1:-.}" > "$handoff/result.json"
}
apply() { # apply <説明> <期待する終了コード> <patch>
  : > "$work/log"; git push -qf origin "$HEAD_SHA:refs/heads/ai/b7"
  [ ! -d "$handoff" ] || cp "$work/$3.patch" "$handoff/changes.patch"
  bash "$scripts/apply-merge.sh" > "$work/out" 2>&1
  check "$1" "$2" "$?"
}
pushed() { git -C "$work/origin.git" "$@"; }
echo "$HEAD_SHA" > "$work/head"; echo PR_競合あり > "$work/labels"

result; apply "解消した結果を push する" 0 good
check "PR の版と main の版を親にする" "$HEAD_SHA $MAIN_SHA" "$(pushed log -1 --format=%P ai/b7)"
check "git の merge と同じ形のメッセージにする" "Merge branch 'main' into ai/b7" "$(pushed log -1 --format=%s ai/b7)"
check "解消した中身と、main の設定の変更を含める" "1 PR main 3/y" "$(pushed show ai/b7:a.txt | paste -sd' ')/$(pushed show ai/b7:.github/x)"
check "main の作業フォルダは変えない" "main/" "$(sed -n 2p a.txt)/$(git status --porcelain)"
check "前に付けたラベルを外す" あり "$(has ">>> pr edit 7 --remove-label PR_競合あり")"
check "競合したファイルと、Claude の説明を書く" "あり/あり" "$(has '- `a.txt`')/$(has "両方の行を残した")"
check "人への通知を止める" なし "$(has @someone)"
: > "$work/labels"; apply "ラベルがなければ、外さずに push する" 0 good
check "ラベルがないときは外さない" なし "$(has "remove-label")"

result '.resolved = false | .summary = "目的が反する"'; apply "Claude が解消できなかったときは、知らせて終わる" 0 good
check "解消できなかったときは、push しない" "$HEAD_SHA" "$(pushed rev-parse ai/b7)"
check "ラベルを付け、Claude の説明とやり直し方を書く" "あり/あり/あり" "$(has ">>> pr edit 7 --add-label PR_競合あり")/$(has "目的が反する")/$(has "Run workflow")"
result; apply "競合の印が残っていれば、知らせて終わる" 0 markers
check "印が残っているときは、push せずにラベルを付ける" "$HEAD_SHA/あり" "$(pushed rev-parse ai/b7)/$(has "--add-label")"
apply "設定のファイルを main と違う中身にしていれば、知らせて終わる" 0 config
check "設定を変えたときは、push せずにラベルを付ける" "$HEAD_SHA/あり" "$(pushed rev-parse ai/b7)/$(has '設定のファイル（`.github/x`）')"
result ".summary = \"$fake_token\""; apply "トークンの形があれば、失敗にする" 1 good
check "トークンがあるときは、push せずにラベルを付ける" "$HEAD_SHA/あり" "$(pushed rev-parse ai/b7)/$(has "--add-label")"
rm -rf "$handoff"; apply "成果物がなければ、知らせて終わる" 0 good
check "成果物がないときは、途中で止まったと書く" "$HEAD_SHA/あり" "$(pushed rev-parse ai/b7)/$(has "解消の途中で止まりました")"
result; echo other > "$work/head"; apply "解消している間に新しい push があれば、何もせずに終わる" 0 good
check "新しい push があるときは、何も書き込まない" "$HEAD_SHA/" "$(pushed rev-parse ai/b7)/$(cat "$work/log")"
echo "$HEAD_SHA" > "$work/head"

# GitHub は、workflows の権限がない App が .github/workflows/ を変える push を、このような文で拒否する
hook="$work/origin.git/hooks/pre-receive"
printf '#!/bin/sh\necho "refusing to allow a GitHub App to create or update workflow .github/workflows/ci.yml without workflows permission" >&2\nexit 1\n' > "$hook"
chmod +x "$hook"
apply "workflows の権限がなくて拒否されたら、知らせて終わる" 0 good
check "権限がないときは、理由を書いてラベルを付ける" "あり/あり" "$(has "kakehashi-ai[bot] には push が許されませんでした")/$(has "--add-label")"
printf '#!/bin/sh\necho "denied" >&2\nexit 1\n' > "$hook"
apply "ほかの理由で拒否されたら、知らせてから失敗にする" 1 good
check "ほかの理由のときも、ラベルを付ける" あり "$(has "push が拒否されました")"
rm -f "$hook"

echo "--- ワークフローとスクリプトの食い違い"
step() { awk '/- name: 成果物にトークンが含まれていないか/ { p=1 } /- name: publish ジョブに渡す/ { p=0 } p' "$workflows/$1"; }
check "成果物の検査は、ai-implement.yml と同じ" "$(step ai-implement.yml | cksum)" "$(step ai-resolve-conflict.yml | cksum)"
# 正規表現を、囲む引用符の手前まで取り出す
config() { grep -oE "\^\(\\\\.github[^']*" "$1"; }
check "設定のファイルの一覧は、scan-conflicts.sh と ai-fix の select-findings.sh で同じ" \
  "$(config "$scripts/../ai-fix/select-findings.sh")" "$(config "$scripts/scan-conflicts.sh")"
check "設定のファイルの一覧は、apply-merge.sh と ai-fix の select-findings.sh で同じ" \
  "$(config "$scripts/../ai-fix/select-findings.sh")" "$(config "$scripts/apply-merge.sh")"
[ -n "$(step ai-resolve-conflict.yml)" ] && [ -n "$(config "$scripts/apply-merge.sh")" ]; check "比べる部分を取り出せている" 0 "$?"

echo
if [ "$failures" -eq 0 ]; then echo "すべて期待どおり"; else echo "${failures}件が期待と違う"; exit 1; fi
