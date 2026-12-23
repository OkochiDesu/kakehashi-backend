#!/usr/bin/env bash
# AI レビューの指示、モデル、上限を、ai-review.yml と tech-writing スキルから読み取り、ファイルに書く。
#
# 目的
#   精度テスト用に指示の写しを置くと、本物とずれ、実際とは違う AI レビューを試すことになる。
#   本物のファイルから毎回読み取り、変える前と後をそのまま比べられるようにする。
#
# 全体の流れ
#
#   きっかけ: review-accuracy.yml の notice ジョブと prepare ジョブ、prepare-case.sh
#     1. ai-review.yml の「id: claude」のステップから、prompt と claude_args を取り出す
#     2. 指示の中の ${{ steps.writing.outputs.rules }} を、tech-writing スキルの「必ず守ること」に置き換える
#     3. claude_args から、モデル、effort、やり取りの上限、返す形（JSON スキーマ）を取り出し、使ってよい値か確かめる
#     4. 設定が同じかを比べるための値を、上のすべてから計算する
#   結果: 出力先に prompt.txt、model、effort、max_turns、schema、id（4の値）を書く。読み取れなければ終了コード 1
#
# 使い方: bash .github/scripts/review-accuracy/read-review-config.sh <読み取るリポジトリのフォルダ> <出力先のフォルダ>
#
# 前提
#   - 使える道具（--tools と --disallowedTools）は読み取らない。PR の版で増やせないように、review-accuracy.yml に書いた値を使う
set -euo pipefail

root=$1
out=$2
workflow="$root/.github/workflows/ai-review.yml"
skill="$root/.claude/skills/tech-writing/SKILL.md"
mkdir -p "$out"

fail() { # fail <理由>
  echo "::error::AI レビューの設定を読み取れません: $1。ai-review.yml の書き方を変えたときは、read-review-config.sh も直してください" >&2
  exit 1
}

# 「id: claude」のステップの、「<名前>: |」の下の文章を、字下げを除いて出す
block() { # block <名前>
  awk -v key="$1" '
    /^      - / { step = 0 }
    /^        id: claude$/ { step = 1 }
    on && /[^ ]/ && !/^            / { on = 0 }
    on { sub(/^            /, ""); print }
    step && $0 == "          " key ": |" { on = 1 }
  ' "$workflow"
}

rules=$(awk '/^## 必ず守ること/ { on = 1; next } /^## / { on = 0 } on && /^- /' "$skill")
[ -n "$rules" ] || fail "tech-writing スキルに「必ず守ること」の章がありません"
prompt=$(block prompt)
[ -n "$prompt" ] || fail "prompt がありません"
# shellcheck disable=SC2016 # $ で始まるのは、置き換える前の文字列
placeholder='${{ steps.writing.outputs.rules }}'
prompt=${prompt//"$placeholder"/"$rules"}
# shellcheck disable=SC2016
[[ "$prompt" != *'${{'* ]] || fail "prompt に、置き換え方の分からない \${{ }} があります"
printf '%s\n' "$prompt" > "$out/prompt.txt"

args=$(block claude_args)
option() { # option <名前>
  sed -nE "s/^--$1 (.*)\$/\\1/p" <<< "$args"
}
model=$(option model)
[[ "$model" =~ ^claude-[a-z0-9-]+$ ]] || fail "モデルの値が「${model}」です"
effort=$(option effort)
[[ "$effort" =~ ^(low|medium|high|xhigh|max)$ ]] || fail "effort の値が「${effort}」です"
max_turns=$(option max-turns)
[[ "$max_turns" =~ ^[1-9][0-9]?$ ]] || fail "max-turns の値が「${max_turns}」です"
schema=$(option json-schema)
schema=${schema#\'}
schema=${schema%\'}
# 引用符が残っていると、ほかの引数を足せてしまう
[[ "$schema" != *\'* ]] || fail "json-schema に ' があります"
schema=$(jq -ce . <<< "$schema") || fail "json-schema が JSON ではありません"
printf '%s\n' "$model" > "$out/model"
printf '%s\n' "$effort" > "$out/effort"
printf '%s\n' "$max_turns" > "$out/max_turns"
printf '%s\n' "$schema" > "$out/schema"
(cd "$out" && cat prompt.txt model effort max_turns schema) | sha256sum | cut -c1-16 > "$out/id"
