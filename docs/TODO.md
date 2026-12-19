# TODO

作業中に見つかった、今は対応していない項目のメモ。終わった項目は消す（記録は Git に残る）。

## 動作未検証

- [ ] `ai-implement.yml` を実際に Issue 登録→PR作成まで1回通して動作確認する
  - 「確認したい点」からフォローアップ Issue を自動作成する処理（`gh issue create`）

## Kotlin プロジェクト本体（まだ雛形がない）

- [ ] `build.gradle.kts` / `settings.gradle.kts` / `gradlew` / `src/` を作成する
- [ ] Claude が生成した PR を検証する CI（`./gradlew build` 等）を用意する
  - 今は devcontainer/mise の定義変更時だけ動く `toolchain-check.yml` しかなく、AI が書いたコードのビルド・テストを自動検証する仕組みがない

## public にするときの手順

理由は [infra-0001](adr/infra-0001-public-repository.md) を参照。上から順に行う。

### public にする前

- [ ] 使える Action を一覧で限定する（[指定の仕方](notes/github-actions.md)）
- [ ] ログと成果物の保存期間を14日にする

### public にした直後

- [ ] Issue と PR を作れる人の制限が残っていることを確認する（[確かめ方](notes/repository-access.md)）
- [ ] `main` を保護する（PR と1人の承認を必須、指摘の解決を必須、強制 push と削除の禁止）
- [ ] `main` からしか使えない Environment を2つ作る（[作り方](notes/github-actions.md)）
- [ ] 外部の人の PR は、承認するまでワークフローを動かさないようにする
- [ ] Secret scanning と push protection を有効にする
- [ ] ここまで終わってから、シークレットを Environment に登録する

## 将来検討（今回は対応しない）

- [ ] 開発者を増やす前に、CODEOWNERS と `main` の保護で `OkochiDesu` の承認を必須にする（理由は [infra-0002](adr/infra-0002-github-app.md)）
- [ ] PR の影響度を評価し、影響が小さいものは AI がマージまで行えるようにする
  - 現状は「Issue 作成」「PR マージ」は人間が担当する前提
  - 前提として、AI が書いたコードのビルド・テストを自動検証する CI が必要
  - 設定を含む PR（`.github/`、`.claude/`、`.githooks/`、`.devcontainer/`、`CLAUDE.md`、`mise.toml`）は、AI だけではマージできないようにする。判定は PR から書き換えられないよう、`main` にあるワークフローで行う
- [ ] CI が失敗したら、Claude が自動で直して CI をやり直す（修正の繰り返し）
  - 前提として、上の「Claude が生成した PR を検証する CI」が必要。最初はビルド・テストの失敗だけを対象にする
  - 自動実装は GitHub App で push するため、PR の CI は起動する見込み。CI の失敗をきっかけに Claude を動かす方法を決める
  - 繰り返しの上限（例: 2回）を決め、超えたら止めて人間に知らせる
  - 修正でも、Claude には読み取り専用のトークンだけを渡し、push は別のジョブで行う
- [ ] 設定とビジネスロジックが混ざった PR を CI で見つける
  - 分けるには PR を作り直す必要があるため、自動で直す対象に含めるのは、ビルド・テストの修正が安定してからにする
- [ ] `mise` 本体のバージョンや Claude Code インストーラ（`curl | sh`）のバージョン固定
