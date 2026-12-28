#!/usr/bin/env bash
# CI が成功した PR が、ドメインモデルを変えたかどうかを調べる。
#
# 目的
#   関係のない PR でも Miro を読んで比べると、Claude の利用枠を使い、要らないコメントが増える。
#   docs/domain/ を変えた PR だけを選ぶ。
#
# 全体の流れ
#
#   きっかけ: domain-model-check.yml の select ジョブ。CI が成功した後か、PR の番号を指定した手動の実行
#     1. 対象の PR を探す
#     2. 次のどれかに当てはまれば、比べない
#          - PR が閉じている、main 向けではない、fork から作られた
#          - CI の後に新しい push があった（新しい方の CI が終わったときに比べる）、下書きである。手動の実行では確かめない
#          - docs/domain/ のファイルを変えていない（置き場所の説明の README.md と、ボードにない具体例の object-examples.md は数えない）
#   結果: ステップの出力に go（true か false）、pr（番号）、sha（比べる版）を書く。変えたファイルを読み取れなければ終了コード 1
#
# 使い方: bash .github/scripts/domain-model-check/select-pr.sh
# 使う環境変数: GH_TOKEN、GH_REPO、HEAD_BRANCH と HEAD_SHA（CI を動かした版。手動では空）、PR_NUMBER（手動のとき）と、GitHub Actions が用意する GITHUB_*
set -euo pipefail

skip() { # skip <理由>
  echo "::notice::比べません: $1"
  echo "go=false" >> "$GITHUB_OUTPUT"
  exit 0
}

fields=number,state,headRefOid,baseRefName,isCrossRepository,isDraft
if [ "$GITHUB_EVENT_NAME" = workflow_dispatch ]; then
  pr=$(gh pr view "$PR_NUMBER" --json "$fields")
else
  # fork にも同じ名前のブランチを作れるので、このリポジトリのものだけを選ぶ
  pr=$(gh pr list --head "$HEAD_BRANCH" --state open --json "$fields" | jq 'map(select(.isCrossRepository | not))[0] // empty')
  [ -n "$pr" ] || skip "開いている PR がありません"
fi
get() { jq -r "$1" <<< "$pr"; } # get <jq の式>
number=$(get .number)
sha=$(get .headRefOid)

[ "$(get .state)" = OPEN ] || skip "PR が開いていません"
[ "$(get .baseRefName)" = main ] || skip "main 向けの PR ではありません"
[ "$(get .isCrossRepository)" = false ] || skip "fork から作られた PR です"
if [ "$GITHUB_EVENT_NAME" != workflow_dispatch ]; then
  [ "$sha" = "$HEAD_SHA" ] || skip "CI の後に新しい push がありました"
  [ "$(get .isDraft)" = false ] || skip "下書きの PR です"
fi

# 名前を変えて docs/domain/ の外に出したときも、モデルの変更として扱う
changed=$(gh api --paginate "repos/${GH_REPO}/pulls/${number}/files?per_page=100" \
  | jq -s '[add[] | .filename, (.previous_filename // empty) | select(startswith("docs/domain/") and (IN("docs/domain/README.md", "docs/domain/object-examples.md") | not))] | length')
[ "$changed" -gt 0 ] || skip "docs/domain/ に、Miro と比べる変更がありません"

{
  echo "go=true"
  echo "pr=$number"
  echo "sha=$sha"
} >> "$GITHUB_OUTPUT"
