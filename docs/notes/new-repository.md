# 別のリポジトリに同じ構成を作る手順

- 最後に確認した日: 2026-12-23

このリポジトリの自動化（Issue からの実装、AI レビュー、自動マージなど）を、別のリポジトリでも使うときに必要な作業の一覧です。**ファイルのコピーと Terraform だけでは動きません。** 鍵の登録など、人間が行う作業が残ります。

手順は、このリポジトリの設定とファイルから書き出したものです。別のリポジトリで通して試したことはありません（未確認）。

## 全体の順番

| 順番 | 作業 | 行う方法 |
| --- | --- | --- |
| 1 | リポジトリを作り、ファイルをコピーして、固有の値を書き換える | 手作業 |
| 2 | GitHub App を用意する | GitHub の画面 |
| 3 | リポジトリの設定を作る | Terraform |
| 4 | Terraform で作れない設定をする | GitHub の画面 |
| 5 | 鍵と変数を登録する | GitHub の画面か `gh` |
| 6 | 動きを確かめてから、自動マージを始める | Issue と PR |

3 を 5 より先に行うのは、鍵の置き場所（Environment）を Terraform が作るためです。

始める前に、次を確かめます。

- **public のリポジトリか**: private では、GitHub の契約によって、`main` の保護（ruleset）と Environment が使えません。[料金の一覧](https://docs.github.com/en/get-started/learning-about-github/githubs-plans)で確かめます。
- **Claude の利用枠**: 利用枠は、同じ Claude のアカウントを使うリポジトリで分け合います。

## 1. ファイルをコピーして書き換える

### コピーするもの

| コピーするもの | 内容 |
| --- | --- |
| `.github/`、`.claude/`、`.githooks/`、`CLAUDE.md` | 自動化の本体と、AI へのルール |
| `infra/github/` | GitHub の設定。`terraform.tfstate` はコピーしない |
| `docs/` | ルール、手順、設計判断。`docs/TODO.md` は作り直す |
| `.devcontainer/`、`mise.toml` | 開発環境 |

`main` への最初の push は、`main` の保護ができる前（3 の前）に行います。

### 書き換える値

残っている古い名前は、次のコマンドで探せます。

```bash
git grep -nE 'OkochiDesu|okochidesu|kakehashi|Iv23li' -- ':!docs/adr' ':!.github/scripts/review-accuracy/cases'
```

| 値 | 主な場所 |
| --- | --- |
| 持ち主とリポジトリの名前、公開先の URL | `infra/github/`、`.claude/scripts/gh-ai.sh`、`README.md`、`docs/` |
| App `kakehashi-ai` の Client ID | `ai-implement.yml`、`ai-fix.yml`、`ai-resolve-conflict.yml`、`.claude/scripts/gh-ai.sh` |
| App `kakehashi-reviewer` の Client ID | `ai-review.yml` |
| App `kakehashi-merger` の App ID | `infra/github/rulesets.tf` |
| bot の名前 `kakehashi-ai`、`kakehashi-reviewer` | ワークフロー、スクリプト、`.claude/`。App の名前を変えるときだけ |
| commit の作成者の名前とメールアドレス | `.claude/settings.json`。App の名前を変えるときだけ |
| Langfuse の接続先 | `record-metrics.yml` の `LANGFUSE_BASE_URL`。地域が日本のままなら変えない |

`kakehashi-merger` の Client ID だけは、ファイルではなく変数に登録します（5）。

### Kotlin 以外のリポジトリで変えるもの

- `ci.yml` のビルドの手順、`setup-toolchain`、`gradle-cache.yml`
- `.github/scripts/pr-impact/files-to-review.jq` の、テストの場所と拡張子（`src/test/` の `.kt`）
- CodeQL の言語（4）と、`dependabot.yml` のパッケージの種類
- AI レビューの精度テストの問題（`review-accuracy/cases/`）。このリポジトリの過去の PR なので、新しく作るまで精度テストは使わない

## 2. GitHub App を用意する

| App | 使うところ | 権限 |
| --- | --- | --- |
| `kakehashi-ai` | commit、push、PR の作成、返信 | Contents、Issues、Pull requests: Read and write。Actions: Read-only |
| `kakehashi-reviewer` | AI レビューの指摘 | Contents: Read-only。Pull requests: Read and write |
| `kakehashi-merger` | 影響の小さい PR のマージ | Contents: Read and write |

- **同じ持ち主のリポジトリ**: 今の App をそのまま使えます。App の「Install App」の設定で、リポジトリを足します。鍵は、リポジトリごとに新しく作ります。漏れたときに、その鍵だけを無効にするためです。
- **別の持ち主や Organization**: App を新しく作ります。作り方は [Claude 用の GitHub App](github-app.md#作り方) と同じです。

## 3. Terraform で設定を作る

使い方は [GitHub の設定を Terraform で変える](terraform-github.md) にあります。新しいリポジトリでは、次の点だけが違います。

1. `versions.tf` の `owner` と `repository`、`repository.tf` の `homepage_url`、`rulesets.tf` の `merger_app_id` を書き換える
2. `imports.tf` は、`github_repository.this` の取り込みだけを残し、ほかを消す。ほかの設定はまだなく、番号も違うため
3. `terraform plan` で、消すもの（destroy）が0件なのを確かめ、`terraform apply` する
4. 作った設定を取り込み直せるように、`imports.tf` に、新しい番号で書き足す

   ```bash
   R=<持ち主>/<リポジトリ>
   gh api "repos/$R/rulesets" --jq '.[] | "\(.name) \(.id)"'
   for e in ai-implement ai-publish ai-review auto-merge github-pages langfuse; do
     echo "$e $(gh api "repos/$R/environments/$e/deployment-branch-policies" --jq '.branch_policies[].id')"
   done
   ```

## 4. Terraform で作れない設定をする

Terraform の GitHub provider 6.13 が対応していないので、画面で設定します。

| 設定 | 画面の場所 | 選ぶもの | 確かめるコマンド（`gh api` の後ろ）と、期待する値 |
| --- | --- | --- | --- |
| CodeQL | Settings > Advanced Security | CodeQL analysis を Default にする | `repos/$R/code-scanning/default-setup --jq .state` が `configured` |
| 脆弱性の非公開の報告 | Settings > Advanced Security | Private vulnerability reporting を有効にする | `repos/$R/private-vulnerability-reporting --jq .enabled` が `true` |
| fork の PR の実行の承認 | Settings > Actions > General | すべての外部の人に承認を求める | `repos/$R/actions/permissions/fork-pr-contributor-approval --jq .approval_policy` が `all_external_contributors` |
| Issue と PR を作れる人 | Settings > General > Features | Collaborators only | [Issue と PR を作れる人の制限](repository-access.md#設定を確かめる) |

「人間の承認」と「main の保護」には、Copilot が作った PR に承認を1人多く求める設定もあります。Terraform では指定できませんが、GitHub の既定で有効になります。

ラベルは、`main` に push すると `sync-labels.yml` が作るので、何もしません。評価の記録を残す `metrics` ブランチも、最初の記録のときに自動でできます。

## 5. 鍵と変数を登録する

値はどこからもコピーできないので、発行し直します。**鍵の値は、ファイル、Issue、チャットに書きません。**

### Environment のシークレットと変数

| Environment | 名前 | 種類 | 値の用意の仕方 |
| --- | --- | --- | --- |
| `ai-implement` | `CLAUDE_CODE_OAUTH_TOKEN` | シークレット | 自分の端末で `claude setup-token` を実行する |
| `ai-publish` | `KAKEHASHI_AI_PRIVATE_KEY` | シークレット | `kakehashi-ai` の `.pem` の中身 |
| `ai-review` | `KAKEHASHI_REVIEWER_PRIVATE_KEY` | シークレット | `kakehashi-reviewer` の `.pem` の中身 |
| `auto-merge` | `KAKEHASHI_MERGER_PRIVATE_KEY` | シークレット | `kakehashi-merger` の `.pem` の中身 |
| `auto-merge` | `KAKEHASHI_MERGER_CLIENT_ID` | 変数 | App の「General」の Client ID |
| `langfuse` | `LANGFUSE_SECRET_KEY` | シークレット | Langfuse に新しいプロジェクトを作り、API キーを発行する |
| `langfuse` | `LANGFUSE_PROJECT_ID` | 変数 | Langfuse の画面の URL の `/project/` の後ろ |
| `langfuse` | `TRANSCRIPT_PRIVATE_KEY` | シークレット | [やり取りの文章を開く鍵](github-actions.md#やり取りの文章を開く鍵)のコマンドで作る |

`github-pages` には何も登録しません。

### リポジトリの変数

| 名前 | 値 | なくても動くか |
| --- | --- | --- |
| `TRANSCRIPT_CERTIFICATE` | `TRANSCRIPT_PRIVATE_KEY` と同じコマンドで登録される | 動く。やり取りの文章が残らない |
| `CLAUDE_MAX_PARALLEL` | 同時に動かす Claude の数 | 動く。1件ずつになる |
| `AUTO_MERGE` | `on` | 動く。自動マージをしない。**6 の確認が終わるまで登録しない** |

### 手元の環境

- `kakehashi-ai` の鍵を devcontainer に置く（[置き方](github-app.md#秘密鍵の置き場所)）
- `gh auth login` で、管理者のアカウントにログインする

## 6. 動きを確かめる

次の順に確かめます。前のものが動かないと、後のものも動きません。

1. PR を1つ作り、CI が成功し、AI レビューが付く
2. Issue に「Issue_Workflows実行依頼」を付けると、PR ができる
3. PR の行にコメントすると、AI が直して返信する
4. CI とレビューが終わった PR に、「PR_確認待ち」と、「PR_影響小」か「PR_要確認」が付く
5. 「PR_影響小」が正しく付くことを数件で確かめてから、`gh variable set AUTO_MERGE --body on` で自動マージを始める

毎日の改善（`daily-improve.yml`）は、`main` に入った次の日の朝6時から自動で動きます。準備が終わるまで止めるときは、Actions の画面で「Disable workflow」を選びます。
