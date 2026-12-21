# GitHub Actions の仕組みと、トークンの守り方

- 最後に確認した日: 2026-12-21

## ワークフローと Action

- **ワークフロー**: `.github/workflows/` に置く、自動処理の手順書。GitHub のサーバーで動く
- **Action**: ワークフローの `uses:` で呼び出す部品。多くは他人のリポジトリにあり、実行するたびにダウンロードされる

```
uses: anthropics/claude-code-action@v1
      作者       リポジトリの名前   ラベル
```

`.claude/skills/` のスキルは、このリポジトリにあるファイルなので、勝手には変わりません。

## ラベルとコミット ID の違い

`@v1` のようなラベルは、作者が後から別の中身に付け替えられます。コミット ID は中身ごとに決まるため、付け替えられません。

```
ラベルで指定したとき
  @v1 ──→ 中身A（安全）
  @v1 ──→ 中身B（盗む）   作者のアカウントを乗っ取った人が付け替える
                          こちらのファイルは変わらないので気づけない

コミット ID で指定したとき
  @a1b2c3… ──→ 中身A      付け替えられても、中身Aのまま
                          変えるには、このリポジトリの PR が必要
```

## 指定の仕方

| 作者 | 指定 | 今使っているもの |
| --- | --- | --- |
| GitHub（`actions/`）と Anthropic（`anthropics/`） | ラベル | `actions/checkout`、`actions/upload-artifact`、`actions/download-artifact`、`actions/create-github-app-token`、`anthropics/claude-code-action` |
| そのほか（個人、OSS、ベンチャーなど） | コミット ID。後ろに版をコメントで書く | `jdx/mise-action`、`devcontainers/ci`、`marocchino/sticky-pull-request-comment`、`crazy-max/ghaction-github-labeler` |

```yaml
uses: <作者>/<リポジトリの名前>@<40桁のコミット ID> # v4.0.0
```

- GitHub の「すべての Action をコミット ID で指定しないと動かない」設定は使えません。ラベルの Action も止まるためです。代わりに、使ってよい Action の一覧へ、そのほかの Action をコミット ID 付きで登録します。
- 使ってよい Action の一覧は、Settings > Actions > General にあります。`oven-sh/setup-bun` も登録しています。`claude-code-action` が中で使うためです。
- コミット ID を更新するときは、使ってよい Action の一覧も更新します。一覧にない ID の Action は動かず、CI が失敗します。
- 更新の PR は、Dependabot が月1回作ります（`.github/dependabot.yml`）。

## main の保護

Settings > Rules > Rulesets の「main の保護」で設定しています。

- PR を通さない変更、強制 push、削除を禁止する
- マージには、1人の承認、すべての指摘の解決、CI（`ci.yml` の `check` ジョブ）と、人間の作業の検査（`human-tasks.yml` の `human-tasks` ジョブ）の成功が必要
- 管理者（リポジトリの持ち主）だけは、PR の画面から承認なしでマージできる。自分で作った PR は自分で承認できないため。直接の push は、管理者もできない

Claude の PR は bot が作るので、この例外を使わず、承認してからマージします。

## Environment の作り方

リポジトリの Settings > Environments で、次の3つを作ります。どれも「Deployment branches and tags」で「Selected branches and tags」を選び、`main` だけを追加します。

| Environment | シークレット | 使うジョブ |
| --- | --- | --- |
| `ai-implement` | `CLAUDE_CODE_OAUTH_TOKEN`（`claude setup-token` で作る） | Claude を動かすジョブ（`ai-implement.yml` の `implement`、`ai-review.yml` の `review`、`ai-fix.yml` の `fix`、`ai-resolve-conflict.yml` の `resolve`） |
| `ai-publish` | `KAKEHASHI_AI_PRIVATE_KEY`（GitHub App `kakehashi-ai` の `.pem` の中身すべて） | push、PR の作成、返信をする、`ai-implement.yml`、`ai-fix.yml`、`ai-resolve-conflict.yml` の `publish` |
| `ai-review` | `KAKEHASHI_REVIEWER_PRIVATE_KEY`（GitHub App `kakehashi-reviewer` の `.pem` の中身すべて） | PR に指摘を書く、`ai-review.yml` の `publish` |

分けるのは、Claude を動かすジョブから App の秘密鍵を使えないようにし、書き込むジョブにも自分の App の鍵だけを渡すためです。リポジトリ全体のシークレットには登録しません。どのブランチのワークフローからも読めてしまうためです。

## 誰から、何で守るか

```
攻撃する人                 入口                             止める仕組み
────────────────────────────────────────────────────────────────────────
Action の作者を            ラベルを付け替える               コミット ID で指定
乗っ取った人

偽物の Action を作る人     似た名前の Action を使わせる     使ってよい Action の一覧

招待した人・AI             別のブランチに、盗む             Environment
                           ワークフローを書く               （main だけが読める）

招待した人・AI             main のワークフローを            main の保護
                           直接書き換える                   （PR と承認が必須）

知らない人                 Issue を作って Claude を動かす   作れる人と起動できる人の制限
```

Issue から起動するときと、CI の終了をきっかけに起動するとき（`workflow_run`）は、どのブランチで作業していても、必ず `main` のワークフローが使われます。PR のレビューの送信（`pull_request_review`）で起動するときは、PR の版が使われ、上の Environment は使えません。

## 参考

- [Action を安全に使う方法（GitHub Docs）](https://docs.github.com/en/actions/reference/security/secure-use)
