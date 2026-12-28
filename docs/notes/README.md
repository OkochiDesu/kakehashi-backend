# notes（技術的な備忘録）

仕組みの説明、設定の手順、つまずいた点を残す場所です。「何を、なぜ決めたか」は [ADR](../adr/README.md) に書きます。

## 一覧

| ファイル | 内容 | どんなときに読むか |
| --- | --- | --- |
| [github-app.md](github-app.md) | Claude 用の GitHub App の仕組みと作り方 | GitHub App の設定や権限を変えるとき、Claude の投稿者の名前や鍵で困ったとき |
| [repository-access.md](repository-access.md) | Issue と PR を作れる人を制限する設定の場所 | Issue や PR を作れる人を変えるとき、知らない人が作れてしまうと分かったとき |
| [security-settings.md](security-settings.md) | 脆弱性の検査と通知（Dependabot、CodeQL、非公開の報告）の設定と、無効にした機能 | セキュリティの設定を変える・点検するとき、Security タブの警告の出どころを知りたいとき |
| [github-actions.md](github-actions.md) | ワークフローと Action の仕組み、Action の指定の仕方、トークンの守り方、Claude のトークンの作り直し方 | ワークフローを書く・変えるとき、Action を追加・更新するとき、Claude のトークンが使えなくなったときか漏れたとき |
| [kotlin-quality-checks.md](kotlin-quality-checks.md) | ktlint と Kover の手元での実行、違反の直し方、カバレッジのレポートの場所。ArchUnit の構造の規則の一覧、違反の直し方、規則の足し方 | Kotlin のコードを書く・直すとき、`./gradlew build` が ktlint か `ArchitectureTests` で失敗したとき、構造の規則を足すとき |
| [postgresql-testcontainers.md](postgresql-testcontainers.md) | PostgreSQL を使うテストの動かし方と、Docker が動いていないときのエラーと対処 | DB を使うテストを書く・動かすとき、テストが Docker のエラーで失敗したとき |
| [miro.md](miro.md) | Miro のボードを読むトークンの作り方、手元と GitHub の置き場所、やめ方 | イベントストーミングのボードを読む設定をするとき、ボードを取得できないとき |
| [new-repository.md](new-repository.md) | 別のリポジトリに同じ構成を作る手順。GitHub の設定をまとめて作る・調べるスクリプト、人間が行う作業、鍵と変数の一覧、書き換える値 | この自動化を別のリポジトリに広げるとき、必要な鍵や設定をすべて知りたいとき、GitHub の設定が変わっていないかを調べるとき |

## 書く基準

- **書く**: このリポジトリに特有の設定や手順、実際につまずいた点
- **書かない**: 公式の文書を読めば分かる一般的な説明（リンクだけを張る）、秘密情報、個人情報

## 書き方

- ファイル名は、内容が分かる英語の短い名前にします。番号は付けません。
- 先頭に「最後に確認した日」を書きます。
- 内容が古くなったら書き直します。手順が実際と違うことに気づいたら、その作業の PR で直します。

## ADR との関係

ADR から notes へリンクします。notes から個別の ADR へはリンクしません。ADR を置き換えたときに、notes を直さなくて済むようにするためです。

ファイル名はなるべく変えません。変えるときは、リンクしている ADR も同じ PR で直します。
