#!/usr/bin/env bash
# docs/domain/ のドメインモデルが、決めた場所に、決めた形で書かれているか調べる。
#
# 目的
#   図ごとに置き場所や見出しが違うと、AI も人間も、守るルールや今回作る範囲を見落とす。
#   ボードの URL を書くと、公開のリポジトリから誰でも見られる。
#
# 全体の流れ
#
#   きっかけ: ci.yml の check ジョブ、または手元での実行
#     1. 決めたフォルダと用語集のほかに、ファイルがないか調べる
#     2. 図のファイルに、Mermaid の図と、必ず書く見出しがあるか調べる
#     3. Miro のボードの URL が書かれていないか調べる。見つけても、URL は表示しない
#   結果: 見つかったものをすべて表示し、1つでもあれば終了コード 1 にする
#
# 使い方: bash .github/scripts/ci/check-domain-model.sh（調べたいリポジトリの中で実行する）
#
# 前提
#   - push する前に手元で気づけるように、まだ git add していないファイルも調べる。.gitignore で除いたファイルは調べない
#   - 内容が正しいかは調べない
#   - 必ず書く見出しは、docs/rules/domain-model.md の表と、.claude/skills/domain-modeling/templates/ と合わせる
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
failures=0
report() { # report <ファイル> <内容>
  echo "::error file=$1::$1: $2"
  failures=$((failures + 1))
}

while IFS= read -r -d '' file; do
  # 消して、まだ git add していないファイルも一覧に出る
  [ -e "$file" ] || continue
  name=${file#docs/domain/}
  if grep -qiE 'miro\.com/(app|welcomeonboard)' "$file"; then
    report "$file" "Miro のボードの URL を消してください。push した後なら、ボードの共有の設定も確かめてください"
  fi

  case "$name" in README.md | glossary.md) continue ;; esac
  if ! [[ "$name" =~ ^(system-context|use-cases|object-examples|domain-models)/[a-z0-9-]+\.md$ ]]; then
    report "$file" "置き場所か名前が違います。docs/rules/domain-model.md の「置き場所」に合わせてください"
    continue
  fi

  case "$name" in
    system-context/*) headings=("使う人と外部システム") ;;
    use-cases/*) headings=("操作") ;;
    object-examples/*) headings=("判断に迷う例") ;;
    domain-models/*) headings=("守るルール" "集約の範囲") ;;
  esac
  grep -qxE '```mermaid[[:space:]]*' "$file" || report "$file" "Mermaid の図がありません"
  # コードの中の「## 」は見出しではない
  written=$(awk '/^```/ { code = !code; next } !code && /^## / { sub(/[[:space:]]+$/, ""); print }' "$file")
  for heading in "${headings[@]}"; do
    grep -qxF "## $heading" <<< "$written" || report "$file" "見出し「## $heading」がありません"
  done
done < <(git ls-files -z --cached --others --exclude-standard -- docs/domain/)

if [ "$failures" -gt 0 ]; then
  echo "${failures}件の問題があります"
  exit 1
fi
echo "ドメインモデルの置き場所と形に、問題はありません"
