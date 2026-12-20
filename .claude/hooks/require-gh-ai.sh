#!/usr/bin/env bash
# Claude が gh で PR や Issue に投稿しようとしたら止め、gh-ai.sh（bot の名前で投稿する）を使うよう Claude に伝える。
#
# 目的
#   手元の Claude が gh をそのまま使うと、人間のアカウントで投稿され、誰が書いたか分からなくなる。
#   ルールに書くだけでは忘れることがあるので、仕組みで止める。
#
# 全体の流れ
#
#   きっかけ: Claude が Bash でコマンドを実行する直前（.claude/settings.json の PreToolUse）
#     1. 秘密鍵があるか確かめる。なければ自分のアカウントで投稿するので、止めない
#     2. コマンドから、文章やコメントなど、実行されない部分を除く
#     3. 残りに、gh での投稿があるか調べる
#   結果: 投稿があれば、止める指示と理由を標準出力に書く。終了コードは常に 0
#
# 前提
#   - 人間への確認は出さない。読み取りのコマンドと git には影響しない

# 鍵がない環境では自分のアカウントで投稿するので、止めない
[ -r "${KAKEHASHI_AI_KEY_FILE:-$HOME/.config/gh/kakehashi-ai.pem}" ] || exit 0

command=$(jq -r '.tool_input.command // empty' 2> /dev/null) || exit 0

# 文章の中の「gh pr create」に反応しないよう、実行されない部分を除く。
# 引用符の中身は Q に置き換え、コメントとヒアドキュメントの本文は消す。"..." の中の $(...) と `...` は実行されるので残す
code=$(awk '
  { text = text $0 "\n" }
  END {
    n = length(text); depth = 0; mode = "code"; prev = "\n"; heredocs = 0
    for (i = 1; i <= n; i++) {
      c = substr(text, i, 1); two = substr(text, i, 2)
      if (mode == "single") { if (c == "\047") mode = "code"; continue }
      if (c == "\\") { i++; if (mode == "code" && substr(text, i, 1) != "\n") out = out "_"; prev = "_"; continue }
      if (two == "$(") { stack[++depth] = mode; mode = "code"; out = out "("; prev = "("; i++; continue }
      if (c == "`") {
        if (depth > 0 && stack[depth] ~ /^tick:/) { mode = substr(stack[depth--], 6); if (mode == "code") out = out ")" }
        else { stack[++depth] = "tick:" mode; mode = "code"; out = out "(" }
        prev = "("; continue
      }
      if (mode == "double") { if (c == "\"") mode = "code"; continue }
      if (c == "\047") { mode = "single"; out = out "Q"; prev = "Q"; continue }
      if (c == "\"") { mode = "double"; out = out "Q"; prev = "Q"; continue }
      if (c == "#" && prev ~ /[ \t\n;&|(]/) { while (i < n && substr(text, i + 1, 1) != "\n") i++; continue }
      if (substr(text, i, 3) == "<<<") { out = out "<<<"; i += 2; prev = "<"; continue }
      if (two == "<<" && match(substr(text, i, 200), /^<<-?[ \t]*["\047\\]?[A-Za-z_][A-Za-z0-9_]*["\047]?/)) {
        word = substr(text, i, RLENGTH); i += RLENGTH - 1
        gsub(/[^A-Za-z0-9_]/, "", word); ends[++heredocs] = word; prev = "Q"; continue
      }
      if (c == "(") stack[++depth] = "code"
      if (c == ")" && depth > 0 && stack[depth] !~ /^tick:/) mode = stack[depth--]
      out = out c; prev = c
      if (c == "\n" && heredocs > 0) {
        for (h = 1; h <= heredocs; h++)
          while (i < n) {
            len = index(substr(text, i + 1), "\n"); line = substr(text, i + 1, len - 1); i += len
            sub(/^\t+/, "", line); if (line == ends[h]) break
          }
        heredocs = 0
      }
    }
    printf "%s", out
  }' <<< "$command")

# 行の先頭か、; & | ( の直後にある gh だけを対象にする。
# GH_REPO=... や env が前に付いた形と、-R / --repo が途中に入った形も対象にする
space='[[:space:]]+'
value='[^[:space:]]*'
prefix="((env|command|exec|time)${space}|[A-Za-z_][A-Za-z0-9_]*=${value}${space})*"
repo="(${space}(-R|--repo)(${space}|=)?${value})*"
post="(pr${repo}${space}(create|comment|review)|issue${repo}${space}(create|comment))"
if grep -qE "(^|[;&|(])[[:space:]]*${prefix}gh${repo}${space}${post}([[:space:];&|)]|\$)" <<< "$code"; then
  jq -n '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny",
    permissionDecisionReason: "gh での投稿は人間の名前になります。gh を bash .claude/scripts/gh-ai.sh に置き換えて、同じ引数で実行し直してください（例: bash .claude/scripts/gh-ai.sh pr create ...）。"}}'
fi
exit 0
