#!/usr/bin/env bash
# PR が変えたファイルのうち、人間が確かめる必要があるものを出す。
#
# 目的
#   影響の小さい PR は、将来、人間が見ずにマージする。どのファイルなら任せてよいかを1か所で決め、
#   AI レビューを動かすか（select-pr.sh）、ラベルを付けるか（update-pr-ready.sh、update-impact-label.sh）の判断が食い違わないようにする。
#
# 全体の流れ
#
#   きっかけ: 上の3つのスクリプト
#     1. PR が変えたファイルを読む
#     2. 次の2つ以外を選ぶ
#          - 文書の追加と変更（docs/ の .md、README.md、SECURITY.md）。
#            AI が従うルール（docs/rules/）と設計判断（docs/adr/）は除く
#          - テストの追加（src/test/ の新しい .kt）。今あるテストの変更は、確かめる内容が弱くなることがあるので除く
#   結果: 人間が確かめるファイルのパスを、1行に1つずつ書く。1つもなければ何も書かない。読み取れなければ終了コード 1
#
# 使い方: bash .github/scripts/pr-impact/list-files-to-review.sh <PR の番号>
# 使う環境変数: GH_TOKEN、GH_REPO
#
# 前提
#   - 消したファイルと、名前を変えたファイルは、種類によらず人間が確かめる
#   - 理由は docs/adr/infra-0023-pr-impact.md
set -euo pipefail

files=$(gh api --paginate "repos/${GH_REPO}/pulls/$1/files?per_page=100" | jq -s '[add[]? | {filename, status}]')
total=$(gh api "repos/${GH_REPO}/pulls/$1" --jq .changed_files)
# GitHub が返すのは3,000件まで。足りないまま判定すると、見ていないファイルを任せてしまう
if [ "$(jq length <<< "$files")" != "$total" ]; then
  echo "::error::#$1: 変えたファイルをすべて読み取れませんでした" >&2
  exit 1
fi
jq -r '.[] | select(
    ((.filename | test("^(docs/.+\\.md|README\\.md|SECURITY\\.md)$") and (test("^docs/(rules|adr)/|(^|/)CLAUDE\\.md$") | not))
      and (.status | IN("added", "modified")))
    or ((.filename | test("^src/test/.+\\.kt$")) and .status == "added")
    | not) | .filename' <<< "$files"
