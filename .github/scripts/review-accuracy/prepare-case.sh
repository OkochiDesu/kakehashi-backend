#!/usr/bin/env bash
# 過去の PR のレビュー前の状態を作り、答えにつながるファイルを作業フォルダから消す。
#
# 目的
#   今の main には、正解の一覧と、問題を直した後のコードがある。そのまま読ませると、AI が答えを見て点数が上がる。
#   実際の AI レビューと同じ配置で、当時の情報だけを読める状態にする。
#
# 全体の流れ
#
#   きっかけ: review-accuracy.yml の review ジョブ。Claude が動く前
#     1. 試す版（target/）から、AI レビューの指示とモデルを読み取り、ステップの出力に書く … read-review-config.sh
#     2. 当時の PR の説明と差分を、.ai/review/ に書く
#     3. 作業フォルダから、.git、.ai、pr/ のほかをすべて消し、試す版の CLAUDE.md と docs/rules/ だけを置く
#   結果: ステップの出力に prompt、model、effort、max_turns、schema を書く
#
# 使い方: bash .github/scripts/review-accuracy/prepare-case.sh <問題の名前>
# 使う環境変数: GITHUB_OUTPUT、RUNNER_TEMP
#
# 前提
#   - リポジトリの一番上で実行する。試す版を target/、問題の PR の版を履歴付きで pr/ に取得しておく
#   - この後のステップで main のファイルを使うときは、先に git checkout で戻す
set -euo pipefail

case_dir=".github/scripts/review-accuracy/cases/$1"
[ -f "$case_dir/case.json" ] || { echo "::error::問題がありません: $1"; exit 1; }
sha=$(jq -r .sha "$case_dir/case.json")
base=$(jq -r .base "$case_dir/case.json")

config="$RUNNER_TEMP/review-config"
bash .github/scripts/review-accuracy/read-review-config.sh target "$config"
# 指示の文章で区切りを閉じられないように、毎回違う区切りを使う
end="END_$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
{
  printf 'prompt<<%s\n' "$end"
  cat "$config/prompt.txt"
  printf '%s\n' "$end"
  for name in model effort max_turns schema; do printf '%s=%s\n' "$name" "$(cat "$config/$name")"; done
} >> "$GITHUB_OUTPUT"

rm -rf .ai/review
mkdir -p .ai/review
cp "$case_dir/request.txt" .ai/review/request.md
# 差分の出し方は、ai-review/collect-pr.sh と同じにする
git -C pr -c core.quotePath=false diff --no-ext-diff --no-textconv --no-color --no-renames "$base" "$sha" > .ai/review/changes.diff
[ -s .ai/review/changes.diff ] || { echo "::error::差分が空です: $1"; exit 1; }

rules=$(mktemp -d)
trap 'rm -rf "$rules"' EXIT
cp target/CLAUDE.md "$rules/"
mkdir "$rules/docs"
cp -R target/docs/rules "$rules/docs/"
# 後の版の履歴も読めないようにする
rm -rf pr/.git
find . -mindepth 1 -maxdepth 1 ! -name .git ! -name .ai ! -name pr -exec rm -rf {} +
cp -R "$rules/." .
ls -A
