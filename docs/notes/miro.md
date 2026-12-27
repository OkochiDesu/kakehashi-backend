# Miro のボードを読むための設定

- 最後に確認した日: 2026-12-27

イベントストーミングのボードを、[fetch-board.sh](../../.github/scripts/event-storming/fetch-board.sh) が Miro の REST API で読みます。そのためのトークンの作り方と置き場所です。

## トークンの作り方

1. Miro の設定の「Your apps」で「Create new app」を選ぶ
2. 「Expire user authorization token」はチェックしない。チェックすると1時間で切れ、作った後は変えられない
3. 「アクセス権限」で `boards:read` だけにチェックする
4. 「アプリをインストールして OAuth トークンを取得」を押し、**読むボードがあるチーム**を選ぶ
5. 表示されたトークンをコピーする

「App Publication Status」「Redirect URI」「ボードピッカー」などは、設定しなくて構いません。

## 置き場所

devcontainer の `~/.config/gh/miro-access-token` に置きます。リポジトリの外にあり、コンテナを作り直しても残ります。devcontainer のターミナルで次を実行し、トークンを貼って Enter を押します。貼った文字は表示されません。

```bash
read -rsp 'トークン: ' t && (umask 077; printf '%s' "$t" > ~/.config/gh/miro-access-token); unset t
```

トークンは、リポジトリのフォルダに置かず、チャットや Issue にも貼りません。

## 使い方

Miro でフレームを選んでリンクをコピーし、Claude Code に「このボードでドメインモデリングして」と頼みます。[domain-modeling スキル](../../.claude/skills/domain-modeling/SKILL.md)が使われます。取得だけを試すときは、次を実行します。

```bash
bash .github/scripts/event-storming/fetch-board.sh '<フレームのリンク>'
```

## トークンをやめるとき

このトークンには期限がありません。漏れたときや使わなくなったときは、先に Miro でアプリを削除し、その後で手元のファイルを消します。ファイルを消すだけでは、トークンは使えるままです。
