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

## public に戻す場合の注意点（private化に伴い保留にした項目）

2026年12月に public から private に変更した。再び public に戻すときは、以下を先に確認する。

- [ ] Settings > Code security で push protection を有効化する（public なら無料。private のままなら GitHub Advanced Security が必要＝有料なので保留でよい）
- [ ] Issue 作成を「過去に contribute したユーザーのみ」に制限するか検討する（誰でも Issue を開けるようになるため、スパム・乱用対策が必要）
- [ ] 誰でも Issue から `ai-implement.yml` を起動できる状態になるため、実行者の制限（Issue 作成者の確認）を入れ直すか検討する。`claude-code-action` も書き込み権限を確認するが、それだけに頼るかを判断する
- [ ] リポジトリに書き込めるアカウントの2段階認証を確認する
- [ ] `.github/README.md` の「private 前提」の記述を public 前提に書き戻す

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
