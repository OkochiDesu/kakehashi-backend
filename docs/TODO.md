# TODO

作業中に見つかった、今は対応していない項目のメモ。

## 動作未検証

- [ ] `ai-implement.yml` を実際に Issue 登録→PR作成まで1回通して動作確認する
  - 「確認したい点」からフォローアップ Issue を自動作成する処理（`gh issue create`）
- [ ] devcontainer を実際にビルドして `post-create.sh` が通ることを確認する

## GitHub 側の設定（手動対応が必要）

- [ ] `main` ブランチに branch protection（PR レビュー必須）を設定
  - GitHub Free の private リポジトリでは使えない。今は `.githooks/pre-push` で手元からの直接 push だけを止めている（`--no-verify` で回避できる）。AI のマージを有効にする時点で GitHub Pro を検討する
- [ ] リポジトリに書き込めるアカウントの2段階認証を必須化（private でも良い習慣として）

## Kotlin プロジェクト本体（まだ雛形がない）

- [ ] `build.gradle.kts` / `settings.gradle.kts` / `gradlew` / `src/` を作成する
- [ ] Claude が生成した PR を検証する CI（`./gradlew build` 等）を用意する
  - 今は devcontainer/mise の定義変更時だけ動く `toolchain-check.yml` しかなく、AI が書いたコードのビルド・テストを自動検証する仕組みがない

## public にするときの手順

理由は [infra-0001](adr/infra-0001-public-repository.md) を参照。

### public にする前

- [x] GitHub アカウントの2段階認証を有効にする
- [x] Issue と PR を作れる人を、招待した人だけに制限する（[設定の場所](notes/repository-access.md)）
- [ ] Claude の「追加利用」がオフになっていることを確認する
- [ ] `ai-implement.yml` を起動できる人を制限し、トークンを Environment から読む
- [ ] 成果物の保存と push の前に、トークンが含まれていないか調べる
- [ ] `jdx/mise-action` と `devcontainers/ci` をコミット ID で指定し、Dependabot の設定を追加する
- [ ] 使える Action を一覧で限定する（上のコミット ID での指定をマージした後）
- [ ] ログと成果物の保存期間を14日にする
- [ ] `.github/README.md` などの「private 前提」の説明を直す

### public にした直後

- [ ] Issue と PR を作れる人の制限が残っていることを確認する
- [ ] `main` を保護する（PR 必須、指摘の解決を必須、強制 push と削除の禁止）
- [ ] `main` からしか使えない Environment を作る
- [ ] 外部の人の PR は、承認するまでワークフローを動かさないようにする
- [ ] Secret scanning と push protection を有効にする
- [ ] 上がすべて終わってから、`CLAUDE_CODE_OAUTH_TOKEN` を Environment に登録する

## 将来検討（今回は対応しない）

- [ ] PR の影響度を評価し、影響が小さいものは AI がマージまで行えるようにする
  - 現状は「Issue 作成」「PR マージ」は人間が担当する前提
  - 前提として、AI が書いたコードのビルド・テストを自動検証する CI が必要
  - 設定を含む PR（`.github/`、`.claude/`、`.githooks/`、`.devcontainer/`、`CLAUDE.md`、`mise.toml`）は、AI だけではマージできないようにする。判定は PR から書き換えられないよう、`main` にあるワークフローで行う
- [ ] CI が失敗したら、Claude が自動で直して CI をやり直す（修正の繰り返し）
  - 前提として、上の「Claude が生成した PR を検証する CI」が必要。最初はビルド・テストの失敗だけを対象にする
  - `GITHUB_TOKEN` で push しても CI は起動しないため、CI を起動する方法を決める（例: 実装・CI・修正を1つのワークフローの中でつなぐ）
  - 繰り返しの上限（例: 2回）を決め、超えたら止めて人間に知らせる
  - 修正でも、Claude には読み取り専用のトークンだけを渡し、push は別のジョブで行う
- [ ] 設定とビジネスロジックが混ざった PR を CI で見つける
  - 分けるには PR を作り直す必要があるため、自動で直す対象に含めるのは、ビルド・テストの修正が安定してからにする
- [ ] `mise` 本体のバージョンや Claude Code インストーラ（`curl | sh`）のバージョン固定
