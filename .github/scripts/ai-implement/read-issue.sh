#!/usr/bin/env bash
# Issue を読み込み、タイトルと本文を、ステップの出力と .ai/review/issue.md に書く（ai-implement.yml の implement ジョブ）。
# Claude が動く前に実行する。
#
# 使う環境変数: GH_TOKEN、ISSUE_NUMBER、RUNNER_TEMP と、GitHub Actions が用意する GITHUB_*
set -eu

# ラベルで始まったときは、ラベルを付けた時点の内容を使う。後から Issue を書き換えられても、人間が確かめていない指示で動かないようにするため。
# 手動の実行では、きっかけの情報に Issue の内容が含まれないので、今の内容を読む
if [ "$GITHUB_EVENT_NAME" = issues ]; then
  jq '.issue | {title, body}' "$GITHUB_EVENT_PATH" > "$RUNNER_TEMP/issue.json"
else
  gh issue view "$ISSUE_NUMBER" --json title,body > "$RUNNER_TEMP/issue.json"
fi

# 確認用の Issue は、回答欄にチェックも補足もなければ、AI が勝手に決めないように止める
answer=$(jq -r '.body // ""' "$RUNNER_TEMP/issue.json" | tr -d '\r' \
  | awk '/^### 回答欄[[:space:]]*$/ { found=1; print "found"; next } /^### / { found=0 } /^---/ { found=0 } found { print }')
if [ -n "$answer" ] && ! printf '%s\n' "$answer" | grep -qE '^[[:space:]]*- \[[xX]\]' \
  && ! printf '%s\n' "$answer" | sed -n '/^補足:/,$p' | sed '1s/^補足://' | grep -q '[^[:space:]]'; then
  message="Issue の「回答欄」が空のため、実装を始めませんでした。選択肢にチェックを付けるか、補足を書いてから、「03_Workflows実行依頼」ラベルをもう一度付けてください。"
  echo "reason=${message}" >> "$GITHUB_OUTPUT"
  echo "::error::${message}"
  exit 1
fi

delim="EOF_$(openssl rand -hex 8)"
{
  echo "title<<$delim"
  jq -r '.title' "$RUNNER_TEMP/issue.json"
  echo "$delim"
  echo "body<<$delim"
  jq -r '.body // ""' "$RUNNER_TEMP/issue.json"
  echo "$delim"
} >> "$GITHUB_OUTPUT"

# レビュー役（.claude/agents/goldfish-review.md）が、依頼の内容をそのまま読めるようにする。.ai/ はコミットされない
mkdir -p .ai/review
jq -r '"# " + .title + "\n\n" + (.body // "")' "$RUNNER_TEMP/issue.json" > .ai/review/issue.md
