# TODO

作業中に見つかった、今は対応していない項目のメモ。終わった項目は消す（記録は Git に残る）。

## 動作未検証

- [ ] 自動実装のレビュー（`goldfish-review`）の2往復目の動きを、GitHub 上で確認する。1往復で終わる場合は確認済み
- [ ] 確認用の Issue の「回答欄」が空のまま実行すると、止まって理由がコメントされることを、GitHub 上で確認する
- [ ] AI レビュー（`ai-review.yml`）が失敗したときに、PR に知らせが書かれることを確認する。自動のレビューが1つの PR で2回まで動き、3回目は始まらないことは確認済み
- [ ] `kakehashi-reviewer` の承認が、`main` の保護で必要な「1人の承認」に数えられないことを確認する（理由は [infra-0004](adr/infra-0004-ai-review.md)）
- [ ] 持ち主が PR で頼んだことの扱い（[infra-0017](adr/infra-0017-owner-requests-priority.md)）のうち、AI レビューの指摘が持ち主の頼みを取り消すものなら、自動修正が直さずに question で返すことを、GitHub 上で確認する。AI レビューが持ち主の頼みによる変更を「頼まれていない変更」と指摘しないことは、#80 で確認済み
- [ ] CodeQL のアラートから Issue を作る仕組み（`codeql-issues.yml`、[infra-0018](adr/infra-0018-codeql-alert-issues.md)）を、GitHub 上で確認する
  - アラートができると Issue が1件でき、「Issue_確認待ち」が付くこと。その Issue に「Issue_Workflows実行依頼」を付けると、自動実装が PR を作れること
  - アラートが閉じると、Issue も閉じること。「完了」で閉じた Issue のアラートが開いたままなら、開き直すこと
- [ ] CI の失敗を AI が直す仕組み（`ai-fix.yml`、[infra-0008](adr/infra-0008-ai-fix-ci-failure.md)）を、実際に CI が失敗した PR で動かし、直して push すること、上限とラベルが働くことを確認する
- [ ] 「PR_確認待ち」ラベル（`pr-ready.yml`、[infra-0009](adr/infra-0009-pr-ready-label.md)）が、実際の PR で、CI と AI レビューと指摘への返信が終わった後に付き、push で外れることを確認する
  - 下書きを解除したとき、CI、AI レビュー、ラベルの順に動くこと
  - Dependabot の PR にも、AI レビューを待たずに付くこと（Dependabot が始めた CI の後の `workflow_run` で、ラベルを書き込めることを含む）
- [ ] main との競合を AI が解消する仕組み（`ai-resolve-conflict.yml`、[infra-0011](adr/infra-0011-ai-resolve-conflict.md)）の、まだ確かめていない場面を確認する
  - 取り込む main に `.github/workflows/` の変更があるとき、`kakehashi-ai` の push が拒否されるか。拒否されたら、ラベル「PR_競合あり」と理由のコメントが付くこと
  - 人間が作った PR に、ラベルと理由のコメントが付き、解消すると外れること

- [ ] 設定の変更を GitHub Actions の Claude に任せる仕組み（[infra-0020](adr/infra-0020-ai-config-changes.md)）を、GitHub 上で確認する
  - 設定（`.claude/skills/` や `.github/scripts/` など）の変更を頼んだ Issue から、PR ができること
  - 設定を変える PR の指摘に、自動修正が対応して push すること。`main` と競合したときに解消すること
  - 設定を変える PR で CI が失敗したとき、直さずに理由と「PR_AI対応不可」が付くこと

## HOOTL の評価（準備中）

AI に任せる範囲を広げてよいかを、感覚ではなく記録と数字で判断できるようにする。記録を見る画面の候補は [Langfuse](https://langfuse.com/)。

- [ ] 評価する項目と、合格の基準の値を決める。次は案
  - 流れ: 決めた順（Issue → 実装 → PR → CI → AI レビュー → 自動の対応 → 承認）に進んだか。途中で止まった回数、人間が手を入れた回数、かかった時間と使用量
  - 品質: 人間の指摘の数、最初の CI が成功した割合、AI レビューが問題を見落とした割合、指摘への対応をやり直した回数
- [ ] 1つの Issue から PR のマージまでを、ひと続きの記録として見られるようにする
  - 今は、実行ごとの記録が Actions の画面に分かれている。Issue と PR の番号を共通の目印にしてつなげる
- [ ] AI の動きに関わる変更（`CLAUDE.md`、`docs/rules/`、スキル、ワークフローの指示、モデル）が入ったら、品質を測り直し、基準を下回れば知らせる
  - 答えが分かっている過去の PR を問題集にし、同じ問題で変更の前後を比べる。最初の候補は、Copilot の指摘が残っている #6、#13、#19、#23、#24
  - 同じ条件でも結果は毎回変わるので、複数回の平均で比べる。測る回数は、Claude の利用枠と合わせて決める
  - 知らせ方は、確認用の Issue（「Issue_確認待ち」）を候補にする。改善案は AI が書き、直すかは人間が決める
- [ ] Langfuse を試し、使うかどうかを ADR に書く
  - 公式の文書で確かめたこと（2026-12-20）: 無料の Hobby は月5万件、さかのぼれるのは30日、利用者は2人、基準を下回ったときの通知は2つまで。通知から GitHub Actions を動かせる。自分のサーバーで動かすこともできる
  - Claude Code の記録を送る方法は、Langfuse のプラグイン（hook）と、Claude Code の OpenTelemetry の2つがある。GitHub Actions の `claude-code-action` で動くかは未確認
  - 外部のサービスに記録を送ることになる。最初は、指示やファイルの中身を送らず、工程の名前、結果、数字だけにする。送るための鍵を、Claude が動くジョブに渡さずに済むかも確かめる
  - 30日より前と比べられるように、点数は別の場所にも残す

## 将来検討（今回は対応しない）

- [ ] 開発者を増やす前に、CODEOWNERS と `main` の保護で、リポジトリの持ち主の承認を必須にする（理由は [infra-0002](adr/infra-0002-github-app.md)）
- [ ] PR の影響度を評価し、影響が小さいものは AI がマージまで行えるようにする
  - 現状は「Issue 作成」「PR マージ」は人間が担当する前提
  - 設定を含む PR（`.github/`、`.claude/`、`.githooks/`、`.devcontainer/`、`CLAUDE.md`、`mise.toml`）は、AI だけではマージできないようにする。判定は PR から書き換えられないよう、`main` にあるワークフローで行う
- [ ] 設定とビジネスロジックが混ざった PR を CI で見つける
  - 分けるには PR を作り直す必要があるため、自動で直す対象に含めるのは、ビルド・テストの修正が安定してからにする
- [ ] `mise` 本体のバージョンや Claude Code インストーラ（`curl | sh`）のバージョン固定
- [ ] ktlint の版（`build.gradle.kts` の `version.set`）と、ktlint のために戻した Kotlin の版（`useVersion`）の更新に気づけるようにする（理由は [impl-0001](adr/impl-0001-ktlint-kover.md)）
  - どちらも文字列で書いているので、Dependabot は更新の PR を作らない
  - 戻す Kotlin の版は、ktlint の `ktlint-rule-engine` の POM にある `kotlin-compiler-embeddable` の版に合わせる
