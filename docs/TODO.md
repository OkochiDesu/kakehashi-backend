# TODO

作業中に見つかった、今は対応していない項目のメモ。終わった項目は消す（記録は Git に残る）。

## 動作未検証

- [ ] 自動実装のレビュー（`goldfish-review`）を GitHub 上で動かし、レビューの回数、2往復目の動き、使用量を確認する。見落としが多ければ、レビュー役のモデルを `opus` に上げる
- [ ] 確認用の Issue の「回答欄」が空のまま実行すると、止まって理由がコメントされることを、GitHub 上で確認する

- [ ] AI レビュー（`ai-review.yml`）を実際の PR で動かし、指摘の内容、2回目のレビュー、失敗したときの知らせを確認する
- [ ] `kakehashi-reviewer` の承認が、`main` の保護で必要な「1人の承認」に数えられないことを確認する（理由は [infra-0004](adr/infra-0004-ai-review.md)）

## Kotlin プロジェクト本体（まだ雛形がない）

- [ ] `build.gradle.kts` / `settings.gradle.kts` / `gradlew` / `src/` を作成する
- [ ] Claude が生成した PR を検証する CI（`./gradlew build` 等）を用意する
  - 今の `ci.yml` が調べるのは、スクリプト、ワークフロー、文書だけ。ここに、ビルドとテストのジョブを加える
- [ ] DB を使うテストを、手元と CI の両方で動かせるようにする
  - [ADR infra-0003](adr/infra-0003-testcontainers.md) で、Testcontainers を使うと決めた。使う DB の種類は未定
  - devcontainer と GitHub Actions の `ubuntu-latest` で、DB のコンテナが起動することを確認する（未確認）

## 将来検討（今回は対応しない）

- [ ] 開発者を増やす前に、CODEOWNERS と `main` の保護で、リポジトリの持ち主の承認を必須にする（理由は [infra-0002](adr/infra-0002-github-app.md)）
- [ ] PR の影響度を評価し、影響が小さいものは AI がマージまで行えるようにする
  - 現状は「Issue 作成」「PR マージ」は人間が担当する前提
  - 前提として、AI が書いたコードのビルド・テストを自動検証する CI が必要
  - 設定を含む PR（`.github/`、`.claude/`、`.githooks/`、`.devcontainer/`、`CLAUDE.md`、`mise.toml`）は、AI だけではマージできないようにする。判定は PR から書き換えられないよう、`main` にあるワークフローで行う
- [ ] 人間と AI レビューが PR に書いた指摘を、Claude が自動で直して返信する
  - レビューの送信をきっかけにする。対象は、リポジトリの持ち主と `kakehashi-reviewer` の指摘だけにする
  - AI の指摘への対応は、1つの PR で2回までにする。`.github/` を変える PR は対象にしない
- [ ] CI が失敗したら、Claude が自動で直して CI をやり直す（修正の繰り返し）
  - 前提として、上の「Claude が生成した PR を検証する CI」が必要。最初はビルド・テストの失敗だけを対象にする
  - 自動実装は GitHub App で push するため、PR の CI は起動する見込み。CI の失敗をきっかけに Claude を動かす方法を決める
  - 繰り返しの上限（例: 2回）を決め、超えたら止めて人間に知らせる
  - 修正でも、Claude には読み取り専用のトークンだけを渡し、push は別のジョブで行う
- [ ] 設定とビジネスロジックが混ざった PR を CI で見つける
  - 分けるには PR を作り直す必要があるため、自動で直す対象に含めるのは、ビルド・テストの修正が安定してからにする
- [ ] `mise` 本体のバージョンや Claude Code インストーラ（`curl | sh`）のバージョン固定
