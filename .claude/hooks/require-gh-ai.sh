#!/usr/bin/env bash
# Claude が gh で PR や Issue に投稿しようとしたら止め、gh-ai.sh（bot の名前で投稿する）を使うよう Claude に伝える。
# 人間への確認は出さない。読み取りのコマンドと git には影響しない

# 鍵がない環境では自分のアカウントで投稿するので、止めない
[ -r "${KAKEHASHI_AI_KEY_FILE:-$HOME/.config/gh/kakehashi-ai.pem}" ] || exit 0

command=$(jq -r '.tool_input.command // empty' 2> /dev/null) || exit 0

# 行の先頭か、; & | ( の直後にある gh だけを対象にする（文章の中の「gh pr create」には反応しない）
if grep -qE '(^|[;&|(])[[:space:]]*gh[[:space:]]+(pr[[:space:]]+(create|comment|review)|issue[[:space:]]+(create|comment))([[:space:]]|$)' <<< "$command"; then
  jq -n '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny",
    permissionDecisionReason: "gh での投稿は人間の名前になります。gh を bash .claude/scripts/gh-ai.sh に置き換えて、同じ引数で実行し直してください（例: bash .claude/scripts/gh-ai.sh pr create ...）。"}}'
fi
exit 0
