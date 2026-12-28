#!/usr/bin/env bash
# domain-model-check/ のスクリプトを試す。
#
# 目的
#   実際の PR で試すと、Claude の利用枠を使い、PR にコメントが残る。
#   何も書き込まずに、対象の選び方とコメントの形が壊れていないかを確かめる。
#
# 全体の流れ
#
#   きっかけ: ci.yml の check ジョブ、または手元での実行
#     1. gh を偽のコマンドに置き換え、PR の情報と前のコメントを用意する
#     2. 場面ごとにスクリプトを動かし、期待する結果と比べる
#     3. ワークフローが、Miro のトークンを取得のステップだけに渡しているかを確かめる
#   結果: 1つでも期待と違えば、すべて試した後で終了コード 1 にする
#
# 使い方: bash .github/scripts/domain-model-check/tests/test-domain-model-check.sh
set -u

scripts=$(cd "$(dirname "$0")/.." && pwd)
workflow="$scripts/../../workflows/domain-model-check.yml"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export GH_REPO=o/r PR_NUMBER=7 WORK="$work" RUNNER_TEMP="$work/tmp" GITHUB_OUTPUT="$work/output"
export GITHUB_SERVER_URL=https://github.com GITHUB_REPOSITORY=o/r GITHUB_RUN_ID=1
mkdir -p "$work/bin" "$work/tmp"
failures=0
# このファイル自体が検査に掛からないように、分けて書く
fake_token="ghp""_aaaaaaaaaaaaaaaaaaaaaaaa"

check() { # check <説明> <期待> <実際>
  if [ "$2" = "$3" ]; then echo "OK  $1"; else echo "NG  $1（期待: $2、実際: $3）"; failures=$((failures + 1)); fi
}

cat > "$work/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in
  "pr list"*) jq -s . "$WORK/pr.json" ;;
  "pr view"*--jq*) jq -r .headRefOid "$WORK/pr.json" ;;
  "pr view"*) cat "$WORK/pr.json" ;;
  *"/pulls/7/files?"*) [ -z "${FAIL_FILES:-}" ] || exit 1; cat "$WORK/files.json" ;;
  *"--method PATCH"*|*"--method POST"*) echo "$3 $4" >> "$WORK/calls"; jq -r .body "$6" > "$WORK/body.md" ;;
  *"/issues/7/comments?"*) cat "$WORK/comments.json" ;;
  *) echo "想定していない gh: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH"

pr() { # pr [変える項目（jq の式）]
  jq -n '{number: 7, state: "OPEN", headRefOid: "new", baseRefName: "main", isCrossRepository: false, isDraft: false}' | jq "${1:-.}" > "$work/pr.json"
}
files() { printf '%s\n' "$@" | jq -R '{filename: .}' | jq -s . > "$work/files.json"; } # files <パス...>

echo "--- 比べる PR を選ぶ"
selected() { # selected <説明> <期待する出力（空白区切り）> [きっかけ]
  : > "$GITHUB_OUTPUT"
  HEAD_BRANCH=feat/a HEAD_SHA=new GITHUB_EVENT_NAME="${3:-workflow_run}" bash "$scripts/select-pr.sh" > "$work/out" 2>&1
  check "$1" "$2" "$(paste -sd' ' "$GITHUB_OUTPUT")"
}
go="go=true pr=7 sha=new"
pr; files README.md docs/domain/use-cases/account.md; selected "ドメインモデルを変えた PR は比べる" "$go"
files README.md src/docs/domain/a.md; selected "ほかのファイルだけなら比べない" go=false
files docs/domain/README.md; selected "置き場所の説明だけなら比べない" go=false
files docs/domain/object-examples/account.md; selected "具体例だけなら比べない" go=false
echo '[{"filename":"docs/a.md","previous_filename":"docs/domain/a.md"}]' > "$work/files.json"; selected "モデルをほかの場所に移したときも比べる" "$go"
files docs/domain/use-cases/account.md
pr '.headRefOid = "newer"'; selected "CI の後に push があれば比べない" go=false
pr '.isDraft = true'; selected "下書きは比べない" go=false
selected "手動なら、下書きも比べる" "$go" workflow_dispatch
pr '.baseRefName = "other"'; selected "main 向けでなければ比べない" go=false
pr '.isCrossRepository = true'; selected "手動でも、fork の PR は比べない" go=false workflow_dispatch
pr '.state = "MERGED"'; selected "手動でも、閉じた PR は比べない" go=false workflow_dispatch
pr; FAIL_FILES=1 selected "変えたファイルを読み取れなければ、対象とも対象外とも決めない" ""

echo "--- コメントに書く"
post() { # post <ボードの取得の結果> <Claude の答え>
  rm -f "$work/calls" "$work/body.md"; touch "$work/calls" "$work/body.md"
  HEAD_SHA=new BOARD="$1" RESULT="$2" bash "$scripts/post-result.sh" > "$work/out" 2>&1
  code=$?
}
has() { grep -cF -- "$1" "$work/body.md"; } # has <文字>
echo '[]' > "$work/comments.json"
none='{"only_in_miro":[],"only_in_model":[],"mismatches":[],"unchecked":[]}'
drift='{"only_in_miro":[{"note":"却下された","detail":"停止申請の後"}],"only_in_model":[{"text":"完全削除 | @someone <img src=x> [a](https://example.com)\n次の行","kind":"コマンド","path":"docs/domain/use-cases/account.md","place":"バッチの右"}],"mismatches":[{"miro":"3日前","model":"3日以上前","question":"どちらにするか"}],"unchecked":["空欄の図形"]}'

post success "$none"
check "ずれがなければ、そう書く" "0 1 0" "$code $(has '確認: ずれなし') $(has '意図したもの')"
check "前のコメントがなければ、作る" "POST repos/o/r/issues/7/comments" "$(cat "$work/calls")"
post success '{"only_in_miro":[],"only_in_model":[],"mismatches":[],"unchecked":["use-cases/ の図はまだない"]}'
check "比べていない所があれば、見出しで分かるようにする" "0 1" "$code $(has '確認: 比べた範囲ではずれなし')"
post success "$drift"
check "ずれの件数を書く" "0 1" "$code $(has '確認: ずれ 3件')"
check "Miro に足す付箋を、色と場所と一緒に書く" 1 "$(has 'コマンド（青） | バッチの右 | docs/domain/use-cases/account.md |')"
check "モデルにない付箋を書く" 1 "$(has '| 却下された | 停止申請の後 |')"
check "食い違いを書く" 1 "$(has '| 3日前 | 3日以上前 | どちらにするか |')"
check "確かめられなかったことを書く" 1 "$(has '- 空欄の図形')"
check "表、通知、HTML、リンクとして働く文字を、そのまま書かない" "0 0 0 1" "$(has '@someone') $(has '<img') $(has '](https://example') $(has '完全削除 \|')"
check "マージを止めないことを書く" 1 "$(has 'マージは止めません')"

post failure ""
check "ボードを取得できなければ、未確認と書く" "0 1 1 0" "$code $(has '確認: 未確認') $(has 'Miro のボードを取得できませんでした') $(has 'ずれなし')"
post success ""
check "Claude が失敗したら、未確認と書く" "0 1 1" "$code $(has '確認: 未確認') $(has 'AI が比べる処理に失敗しました')"
post "" ""
check "Miro を読む前に失敗したら、Miro の案内をせずに未確認と書く" "0 1 0 1" "$code $(has '確認: 未確認') $(has 'Miro のボードを取得できませんでした') $(has '準備の途中で失敗')"

jq -n '[{id: 1, user: {login: "someone"}, body: "<!-- domain-model-check -->"}, {id: 2, user: {login: "github-actions[bot]"}, body: "ほかの知らせ"}, {id: 3, user: {login: "github-actions[bot]"}, body: "<!-- domain-model-check -->\n前の結果"}]' > "$work/comments.json"
post success "$none"
check "自分の前のコメントだけを書き換える" "PATCH repos/o/r/issues/comments/3" "$(cat "$work/calls")"
pr '.headRefOid = "newer"'; post success "$none"
check "比べている間に push があれば、書かない" "0 " "$code $(cat "$work/calls")"
pr; post success "$(jq -c --arg t "$fake_token" '.unchecked = [$t]' <<< "$none")"
check "トークンの形の文字があれば、書かずに失敗する" "1 " "$code $(cat "$work/calls")"
post success '{"only_in_miro":[],"only_in_model":[{"text":"a","kind":"不明","path":"b","place":"c"}],"mismatches":[],"unchecked":[]}'
check "知らない種類の付箋なら、書かずに失敗する" "1 " "$([ "$code" = 0 ] && echo 0 || echo 1) $(cat "$work/calls")"

echo "--- ワークフローの設定"
check "Miro のトークンを使うのは、取得のステップだけ" 1 "$(grep -c 'secrets.MIRO_ACCESS_TOKEN' "$workflow")"
check "Claude に、ファイルを読む道具だけを渡す" "$(grep -hE '^ +--(tools|disallowedTools) ' "$workflow" | sort)" "$(grep -hE '^ +--(tools|disallowedTools) ' "$scripts/../../workflows/ai-review.yml" | sort)"
for job in compare publish; do
  check "同じ PR の $job を、1つずつ動かす" 1 "$(grep -cF "group: domain-model-check-$job-\${{ needs.select.outputs.pr }}" "$workflow")"
done
check "Claude のやり取りを、ログにも成果物にも残さない" 0 "$(grep -cE 'show_full_output|display_report|upload-artifact|execution_file' "$workflow")"

if [ "$failures" -gt 0 ]; then echo "$failures 件が期待と違います"; exit 1; fi
echo "すべて期待どおり"
