#!/usr/bin/env bash
# .claude/ と .github/ に触れる Bash コマンドのうち、参照だけのものは通し、それ以外は確認する。
# 判断できないものは「確認する」に倒す。
ask() {
  printf '%s' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":".claude/ または .github/ を変更する可能性のあるコマンドのため確認します"}}'
  exit 0
}
cmd=$(jq -er '.tool_input.command') || ask
# フォルダ名としての .claude / .github だけを対象にする（docs.github.com などの URL は含めない）
protected='\.(claude|github)([^[:alnum:].]|$)'
grep -Eq "$protected" <<< "$cmd" || exit 0

# 無害なリダイレクトを除いたうえで、書き込みやコマンドの埋め込みがあれば確認する
rest=$(sed -E 's#[0-9]?>&[0-9]##g; s#[0-9&]?>>? ?/dev/null([[:space:];|&]|$)#\1#g' <<< "$cmd")
grep -Eq '[<>`]|\$\(' <<< "$rest" && ask

# 参照用コマンド。sed は「sed -n 10,20p」の形（行の表示）、bash は構文チェック（-n）だけを通す
readonly_cmd='^((cat|ls|head|tail|wc|grep|stat|echo|jq|pwd|true)|git (status|ls-files)|bash -n)([[:space:]]|$)'
sed_print='^sed -n ["'\'']?[0-9]+(,([0-9]+|\$))?p["'\'']?([[:space:]]+[^-[:space:]][^[:space:]]*)+[[:space:]]*$'

# ; & | 改行で区切り、すべてが参照用コマンドであることを確かめる
while IFS= read -r seg; do
  seg="${seg#"${seg%%[![:space:]]*}"}"
  # ループの枠（for f in ... / do / done）は、中のコマンドだけを見る
  [[ $seg =~ ^for[[:space:]]+[a-z_]+[[:space:]]+in[[:space:]] ]] && continue
  [[ $seg =~ ^done[[:space:]]*$ ]] && continue
  [[ $seg =~ ^do[[:space:]]+(.*)$ ]] && seg="${BASH_REMATCH[1]}"
  [ -z "$seg" ] && continue
  if [[ $seg =~ ^cd[[:space:]] ]]; then
    grep -Eq "$protected" <<< "$seg" && ask
    continue
  fi
  grep -Eq "$readonly_cmd" <<< "$seg" || grep -Eq "$sed_print" <<< "$seg" || ask
done < <(tr ';&|' '\n' <<< "$rest")
exit 0
