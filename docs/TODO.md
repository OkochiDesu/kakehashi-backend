# TODO

作業中に見つかった、今は対応していない項目のメモ。終わった項目は消す（記録は Git に残る）。

## GitHub 上の動きを確かめること

仕組みはできていて、GitHub 上で実際に動くところをまだ見ていないもの。その場面が起きたときに確かめる。

### Issue からの自動実装

- [ ] 自動実装のレビュー（`goldfish-review`）の2往復目が動くこと。1往復で終わる場合は確認済み
- [ ] 確認用の Issue の「回答欄」が空のまま実行すると、止まって理由がコメントされること

### AI レビューと自動修正

- [ ] `kakehashi-reviewer` の承認が、`main` の保護で必要な「1人の承認」に数えられないこと（理由は [infra-0004](adr/infra-0004-ai-review.md)）
- [ ] AI レビューの指摘が持ち主の頼みを取り消すものなら、自動修正が直さずに question で返すこと（[infra-0017](adr/infra-0017-owner-requests-priority.md)）
- [ ] CI が失敗した PR を AI が直して push し、2回で止まること（[infra-0008](adr/infra-0008-ai-fix-ci-failure.md)）。Claude を始められないときに「PR_AI対応不可」が付くことは、#122 で確認済み

### PR のラベルと自動マージ

- [ ] 下書きを解除したとき、CI、AI レビュー、「PR_確認待ち」の順に進むこと（[infra-0009](adr/infra-0009-pr-ready-label.md)）
- [ ] 「PR_AI修正中」が、自動修正と競合の解消の間だけ付くこと（[infra-0031](adr/infra-0031-ai-working-labels.md)）
- [ ] 「PR_確認不要」が、push で外れること
- [ ] AI レビューの1回目に指摘があり、直した版の2回目が「指摘なし」の PR に、「PR_確認不要」が付くこと（[infra-0023](adr/infra-0023-pr-impact.md)）
- [ ] `kakehashi-merger` が、`main` の保護のうち承認のほかの条件を飛ばせないこと（[infra-0026](adr/infra-0026-auto-merge.md)）
- [ ] 自動でマージした後に、元の Issue が閉じること。#129 では閉じなかったので、スクリプトが閉じるように直した
- [ ] 自動でマージした PR の取り消しの PR を作ると自動マージが止まり、「PR_自動マージ」を外すと再開すること

### ドメインモデルと Miro の確認

- [ ] `docs/domain/` のモデルを変える PR に、比べた結果のコメントが1つ付き、次の push で書き換わること（[infra-0034](adr/infra-0034-domain-model-check.md)）

### main との競合の解消

- [ ] 設定を変える PR の競合を、AI が解消すること（[infra-0020](adr/infra-0020-ai-config-changes.md)）
- [ ] 取り込む `main` に `.github/workflows/` の変更があり、`kakehashi-ai` の push が拒否されたら、「PR_競合あり」と理由のコメントが付くこと（[infra-0011](adr/infra-0011-ai-resolve-conflict.md)）

### CodeQL のアラートの Issue

- [ ] アラートができると、「Issue_確認待ち」が付いた Issue が1件できること（[infra-0018](adr/infra-0018-codeql-alert-issues.md)）
- [ ] その Issue に「Issue_Workflows実行依頼」を付けると、自動実装が PR を作れること
- [ ] アラートが閉じると Issue も閉じること。「完了」で閉じた Issue のアラートが開いたままなら、開き直すこと

## これから行うこと

| 始める時期 | 見出し |
| --- | --- |
| 最初の機能を AI に頼む前 | アプリの設計 |
| いつでもよい | 評価の記録、別のリポジトリへの展開 |
| 実績がたまったとき | AI に任せる範囲 |

### アプリの設計

- [ ] アプリの設計（アーキテクチャ）と、実装の文書の置き場所を決める

### 評価の記録

PR ごとの数字、使った道具、やり取りの文章は記録している（[record-metrics.md](../.github/docs/record-metrics.md)）。途中の動きが想定どおりかを判定する仕組みは、まだない。次の順に進める。

1. [ ] 人間が、Langfuse で10件ほどの実行を読み、良かった点とおかしい点を一言ずつ残す
2. [ ] 読んだ結果から、想定どおりかを○×で判定する項目を決める。使った道具の記録から、機械で判定できるものだけにする
   - 候補は、ビルドとテストの実行、レビュー役の呼び出し、許可されなかった操作がないこと、途中で止まっていないこと
3. [ ] ○×を自動で判定し、Langfuse の点数に足す
4. [ ] ○×で足りないものがあれば、AI による採点を足すかを決める。人間が残した良し悪しと合うかを確かめてから使う

ほかに、次の2つが残っている。

- [ ] Langfuse を使い続けるかを決め、ADR に書く。その前に、次の2つを GitHub Actions の Claude が動いた PR の記録で確かめる（[infra-0022](adr/infra-0022-record-tool-usage.md)）
  - プロンプト、返答、使った道具と時刻が、画面で読めること
  - 1つの PR で送る件数が、無料の範囲（月5万件）に収まること
- [ ] マージせずに閉じた PR も数える

### AI に任せる範囲

- [ ] 毎日の改善の PR を10件ほど見て、設定とスクリプトに範囲を広げるかを決める（[infra-0025](adr/infra-0025-daily-improve.md)）。AI への指示を変える PR には、[精度テスト](../.github/docs/review-accuracy.md)の結果を載せる
- [ ] 影響レベル小の PR が10件続けて、取り消しも、後からの直しもなくマージされたら、影響レベル中も自動でマージする（[infra-0026](adr/infra-0026-auto-merge.md)）
- [ ] 最初の機能ができたら、アプリの実装の PR で見つかった不具合を、精度テストの問題に足す（[入れ替え方](../.github/docs/review-accuracy.md#問題の入れ替え)）
- [ ] 自動実装の精度テストを作るかを決める

### 別のリポジトリへの展開

- [ ] kakehashi-frontend で、Langfuse、毎日の改善、AI による指摘への修正も動かし、足りない作業を[手順書](notes/new-repository.md)に書き足す
- [ ] 3つ目のリポジトリを作るときに、kakehashi-frontend からテンプレート用のリポジトリを作る（[infra-0028](adr/infra-0028-language-parts.md)）

## 将来検討（今回は対応しない）

- [ ] 開発者を増やす前に、CODEOWNERS と `main` の保護で、リポジトリの持ち主の承認を必須にする（理由は [infra-0002](adr/infra-0002-github-app.md)）
- [ ] 設定とビジネスロジックが混ざった PR を CI で見つける
  - 分けるには PR を作り直す必要があるため、自動で直す対象に含めるのは、ビルド・テストの修正が安定してからにする
- [ ] `mise` 本体のバージョンや Claude Code インストーラ（`curl | sh`）のバージョン固定
- [ ] ktlint の版（`build.gradle.kts` の `version.set`）と、ktlint のために戻した Kotlin の版（`useVersion`）の更新に気づけるようにする（理由は [impl-0001](adr/impl-0001-ktlint-kover.md)）
  - どちらも文字列で書いているので、Dependabot は更新の PR を作らない
  - 戻す Kotlin の版は、ktlint の `ktlint-rule-engine` の POM にある `kotlin-compiler-embeddable` の版に合わせる
