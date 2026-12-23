#!/usr/bin/env bash
# 精度テストで試す版と、問題の一覧を決める。
#
# 全体の流れ
#
#   きっかけ: review-accuracy.yml の prepare ジョブ
#     1. PR_NUMBER が空なら main の今の版、あれば PR の最新の版を、試す版にする。fork の PR なら止める
#     2. cases/ のフォルダから、問題の名前と版の一覧を作る
#     3. 問題、回数、採点の方法（review-accuracy.yml の「id: judge」のステップ）が同じ結果どうしだけを比べられるように、一覧の値を計算する
#   結果: ステップの出力に sha、cases、cases_id、runs を書く。試せない PR なら終了コード 1
#
# 使い方: bash .github/scripts/review-accuracy/select-target.sh
# 使う環境変数: GH_TOKEN、GH_REPO、PR_NUMBER（空でもよい）、RUNS（1問の回数）、GITHUB_SHA、GITHUB_REF、GITHUB_OUTPUT
set -euo pipefail

cases=$(cd "$(dirname "$0")/cases" && pwd)
if [ "$GITHUB_REF" != refs/heads/main ]; then
  echo "::error::「Use workflow from」には main を選んでください。Claude のトークンは main からしか使えません"
  exit 1
fi

sha=$GITHUB_SHA
if [ -n "$PR_NUMBER" ]; then
  [[ "$PR_NUMBER" =~ ^[1-9][0-9]*$ ]] || { echo "::error::PR の番号が正しくありません: $PR_NUMBER"; exit 1; }
  pr=$(gh pr view "$PR_NUMBER" --json isCrossRepository,headRefOid)
  if [ "$(jq -r .isCrossRepository <<< "$pr")" != false ]; then
    echo "::error::fork の PR は試せません。PR の中の指示で Claude が動くためです"
    exit 1
  fi
  sha=$(jq -r .headRefOid <<< "$pr")
fi

list=$(for file in "$cases"/*/case.json; do
  jq --arg name "$(basename "$(dirname "$file")")" '{name: $name, sha}' "$file"
done | jq -cs .)
# 採点のモデルや指示が違うと、同じレビューでも点数が変わる
workflow="$(dirname "$0")/../../workflows/review-accuracy.yml"
judge=$(awk '/^      - / { on = 0 } /^        id: judge$/ { on = 1 } on' "$workflow")
[[ "$judge" == *"--model "* ]] || { echo "::error::review-accuracy.yml に採点のステップ（id: judge）が見つかりません"; exit 1; }
cases_id=$({ echo "$RUNS"; echo "$judge"; cat "$cases"/*/case.json "$cases"/*/request.txt; } | sha256sum | cut -c1-16)
{
  echo "sha=$sha"
  echo "cases=$list"
  echo "cases_id=$cases_id"
  echo "runs=$(jq -cn --argjson runs "$RUNS" '[range(1; $runs + 1)]')"
} >> "$GITHUB_OUTPUT"
echo "試す版: $sha、問題: $(jq length <<< "$list") 件"
