#!/usr/bin/env bash
# fetch-board.sh が、ボードを漏れなく表にし、読めないときは止まることを試す。
#
# 目的
#   付箋の漏れや色の取り違えに気づかないと、間違った内容をもとにドメインモデルを作ってしまう。
#   トークンや付箋の文章がログに出ると、公開のリポジトリでは誰でも見られる。どちらも起きないことを確かめる。
#
# 全体の流れ
#
#   きっかけ: ci.yml の check ジョブ、または手元での実行
#     1. 一時フォルダに、Miro の API の代わりに決まった応答を返す curl を作る
#     2. 場面ごとに応答を変えて fetch-board.sh を動かし、期待する結果と比べる
#   結果: 1つでも期待と違えば、すべて試した後で終了コード 1 にする
#
# 使い方: bash .github/scripts/event-storming/tests/test-event-storming.sh
set -u

script=$(cd "$(dirname "$0")/.." && pwd)/fetch-board.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0
url='https://miro.com/app/board/uXtest_1=/?moveToWidget=100&cot=14'

mkdir -p "$work/bin"
cat > "$work/bin/curl" <<'CURL'
#!/usr/bin/env bash
# 引数を記録し、URL に合う応答のファイルを返す。なければ 404
printf '%s\n' "$*" >> "$FAKE/args"
cat >> "$FAKE/stdin"
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out=$2; shift ;;
    https://*) name=${1#*/boards/uXtest_1=/} ;;
  esac
  shift
done
name=${name//[\/?&=%]/_}
if [ -f "$FAKE/status" ]; then echo '{"message":"秘密の応答"}' > "$out"; cat "$FAKE/status"; exit 0; fi
if [ -f "$FAKE/$name" ]; then cp "$FAKE/$name" "$out"; printf 200; else echo '{}' > "$out"; printf 404; fi
CURL
chmod +x "$work/bin/curl"

setup() {
  rm -rf "$work/fake" "$work/repo"
  mkdir -p "$work/fake" "$work/repo/.ai/event-storming"
  echo 古い内容 > "$work/repo/.ai/event-storming/board.md"
  cat > "$work/fake/items_limit_50" <<'JSON'
{"total":5,"cursor":"a=b","data":[
{"id":"100","type":"frame","data":{"title":"試験 フレーム"},"position":{"x":0,"y":0}},
{"id":"2","type":"sticky_note","data":{"content":"<p>注文が</p><p>確定&lt;した&gt; | &#39;済&#39;</p>"},"position":{"x":300.4,"y":10,"relativeTo":"parent_top_left"},"parent":{"id":"100"}},
{"id":"1","type":"sticky_note","style":{"fillColor":"light_blue"},"data":{"content":"<p>注文\u200bする</p>"},"position":{"x":100,"y":10,"relativeTo":"parent_top_left"},"parent":{"id":"100"}}]}
JSON
  cat > "$work/fake/items_limit_50_cursor_a_3Db" <<'JSON'
{"total":5,"data":[
{"id":"3","type":"shape","data":{"content":""},"position":{"x":5,"y":90,"relativeTo":"parent_top_left"},"parent":{"id":"100"}},
{"id":"9","type":"text","data":{"content":"外の文章"},"position":{"x":5,"y":90}}]}
JSON
  cat > "$work/fake/connectors_limit_50" <<'JSON'
{"total":3,"data":[
{"id":"c1","startItem":{"id":"1"},"endItem":{"id":"2"},"style":{"endStrokeCap":"arrow"},"captions":[{"content":"<p>成功</p>"}]},
{"id":"c2","startItem":{"id":"2"},"style":{}},
{"id":"c3","startItem":{"id":"9"},"endItem":{"id":"9"},"style":{}}]}
JSON
  echo '{"id":"2","style":{"fillColor":"orange"}}' > "$work/fake/sticky_notes_2"
  echo '{"id":"3","style":{"fillColor":"#f16c7f"}}' > "$work/fake/shapes_3"
}

run() { # run [URL]
  (cd "$work/repo" && FAKE="$work/fake" PATH="$work/bin:$PATH" MIRO_ACCESS_TOKEN="${token-secret-token}" \
    MIRO_ACCESS_TOKEN_FILE="$work/token" bash "$script" "${1-$url}") > "$work/log" 2>&1
  code=$?
}

check() { # check <名前> <条件のコマンド...>
  local name=$1
  shift
  if "$@"; then echo "成功: $name"; else
    echo "失敗: $name"
    sed 's/^/    /' "$work/log"
    failures=$((failures + 1))
  fi
}
board="$work/repo/.ai/event-storming/board.md"
has() { grep -qF -- "$1" "$board"; }           # has <board.md にあるはずの文字>
lacks() { ! grep -qF -- "$1" "$2"; }           # lacks <ないはずの文字> <ファイル>
stopped() { [ "$code" = 1 ] && grep -qF -- "$1" "$work/log" && [ ! -e "$board" ]; } # stopped <エラーの文字>

setup; run
check "取得に成功する" test "$code" = 0
check "色が一覧にあれば、そのまま使う" has '| `1` | sticky_note | light_blue | 100 | 10 | フレーム | `100` | 注文する |'
check "色が一覧になければ取り直し、記号と段落を読める形にする" has "| \`2\` | sticky_note | orange | 300 | 10 | フレーム | \`100\` | 注文が / 確定<した> \\| '済' |"
check "2ページ目の図形も読み、文章がなければ空と書く" has '| `3` | shape | #f16c7f | 5 | 90 | フレーム | `100` | （空） |'
check "線を、始点と終点の文章で書く" has "| 注文する \`1\` | 注文が / 確定<した> \\| '済' \`2\` | arrow | 成功 |"
check "端がつながっていない線も書く" has '| （つながっていない） | 不明 |'
check "フレームの外は書かない" lacks '外の文章' "$board"
check "件数を表示する" grep -qF '付箋と図形など 3、線 2' "$work/log"
check "付箋の文章をログに出さない" lacks '注文' "$work/log"
check "トークンをログに出さない" lacks 'secret-token' "$work/log"
check "トークンを curl の引数に渡さない" lacks 'secret-token' "$work/fake/args"
check "トークンを標準入力で渡す" grep -qF 'Bearer secret-token' "$work/fake/stdin"

setup; run 'https://miro.com/app/board/uXtest_1=/'
check "フレームの指定がなければ、ボード全体を読む" has '外の文章'
check "フレームに入っていなければ、フレームをなしと書く" has '| `9` | text | なし | 5 | 90 | ボード | なし | 外の文章 |'

setup
# 位置だけで並べると、2つのフレームの付箋が交互になる
cat > "$work/fake/items_limit_50" <<'JSON'
{"total":6,"data":[
{"id":"200","type":"frame","data":{"title":"フレーム B"},"position":{"x":900,"y":0}},
{"id":"100","type":"frame","data":{"title":"フレーム A"},"position":{"x":0,"y":0}},
{"id":"21","type":"sticky_note","style":{"fillColor":"violet"},"data":{"content":"B の1枚目"},"position":{"x":243,"y":200,"relativeTo":"parent_top_left"},"parent":{"id":"200"}},
{"id":"12","type":"sticky_note","style":{"fillColor":"orange"},"data":{"content":"A の2枚目"},"position":{"x":386,"y":200,"relativeTo":"parent_top_left"},"parent":{"id":"100"}},
{"id":"22","type":"sticky_note","style":{"fillColor":"light_blue"},"data":{"content":"B の2枚目"},"position":{"x":100,"y":300,"relativeTo":"parent_top_left"},"parent":{"id":"200"}},
{"id":"11","type":"sticky_note","style":{"fillColor":"orange"},"data":{"content":"A の1枚目"},"position":{"x":100,"y":200,"relativeTo":"parent_top_left"},"parent":{"id":"100"}}]}
JSON
echo '{"total":0,"data":[]}' > "$work/fake/connectors_limit_50"
run 'https://miro.com/app/board/uXtest_1=/'
check "フレームが2つあれば、1つ目のフレームの ID を付箋の行に書く" has '| `11` | sticky_note | orange | 100 | 200 | フレーム | `100` | A の1枚目 |'
check "フレームが2つあれば、2つ目のフレームの ID を付箋の行に書く" has '| `21` | sticky_note | violet | 243 | 200 | フレーム | `200` | B の1枚目 |'
order=$(sed -n 's/^| `\([0-9]*\)` | sticky_note .*/\1/p' "$board" | paste -sd ' ')
check "フレームが2つあれば、付箋をフレームごとにまとめ、上から、左から並べる" test "$order" = '11 12 21 22'

for case in '401:無効か、期限が切れて' '403:ボードを読めません' '404:ボードを読めません' '429:回数の上限' '500:API が失敗しました（500）'; do
  setup; printf '%s' "${case%%:*}" > "$work/fake/status"; run
  check "${case%%:*} なら止まり、古い内容を残さない" stopped "${case#*:}"
  check "${case%%:*} の応答をログに出さない" lacks '秘密の応答' "$work/log"
done

setup; sed -i 's/"total":5/"total":6/' "$work/fake/items_limit_50_cursor_a_3Db"; run
check "一部しか取得できなければ止まる" stopped '一部を取得できませんでした'

setup; run "${url/=100/=1}"
check "フレームでない番号なら止まる" stopped 'フレームではありません'

setup; run 'https://example.com/app/board/uXtest_1=/'
check "Miro の URL でなければ止まる" stopped 'URL を読み取れません'

setup; token='' run
check "トークンがなければ止まる" stopped 'トークンがありません'

setup; printf 'file-token\n' > "$work/token"; token='' run
check "トークンをファイルから読む" grep -qF 'Bearer file-token' "$work/fake/stdin"

setup; token=$'a"\nurl = "https://example.com' run
check "トークンに改行や引用符があれば止まる" stopped '使えない文字'

[ "$failures" = 0 ] || { echo "$failures 件失敗しました"; exit 1; }
echo "すべて成功しました"
