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

### 手元

devcontainer の `~/.config/gh/miro-access-token` に置きます。リポジトリの外にあり、コンテナを作り直しても残ります。devcontainer のターミナルで次を実行し、トークンを貼って Enter を押します。貼った文字は表示されません。

```bash
read -rsp 'トークン: ' t && (umask 077; printf '%s' "$t" > ~/.config/gh/miro-access-token); unset t
```

トークンは、リポジトリのフォルダに置かず、チャットや Issue にも貼りません。

### GitHub Actions

[ドメインモデルと Miro の確認](../../.github/docs/domain-model-check.md)が使います。Environment `event-storming` に、次の3つを登録します。1行ずつ実行し、値を聞かれたら貼って Enter を押します。

```bash
gh secret set MIRO_ACCESS_TOKEN --repo OkochiDesu/kakehashi-backend --env event-storming
gh secret set MIRO_BOARD_URL --repo OkochiDesu/kakehashi-backend --env event-storming
gh secret set CLAUDE_CODE_OAUTH_TOKEN --repo OkochiDesu/kakehashi-backend --env event-storming
```

- `MIRO_BOARD_URL` は、モデルの元にするフレームのリンクです。公開しないように、変数ではなくシークレットにします。
- `CLAUDE_CODE_OAUTH_TOKEN` は、自分の端末で `claude setup-token` を実行して作ります。

## 使い方

Miro でフレームを選んでリンクをコピーし、Claude Code に「このボードでドメインモデリングして」と頼みます。[domain-modeling スキル](../../.claude/skills/domain-modeling/SKILL.md)が使われます。取得だけを試すときは、次を実行します。

```bash
bash .github/scripts/event-storming/fetch-board.sh '<フレームのリンク>'
```

## トークンをやめるとき

このトークンには期限がありません。漏れたときや使わなくなったときは、先に Miro でアプリを削除し、その後で手元のファイルと GitHub のシークレットを消します。ファイルとシークレットを消すだけでは、トークンは使えるままです。
