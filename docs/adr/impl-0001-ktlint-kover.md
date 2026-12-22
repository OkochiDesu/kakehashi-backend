# impl-0001: 静的解析に ktlint、カバレッジに Kover を使い、どちらも ./gradlew build に入れる

- 状態: 承認
- 日付: 2026-12-22

## 決めたこと

- 静的解析には ktlint（Gradle プラグイン `org.jlleitschuh.gradle.ktlint`）を使います。規則は既定のままで、`./gradlew build` の `check` の中で動き、違反があると失敗します。
- カバレッジには Kover（`org.jetbrains.kotlinx.kover`）を使います。`./gradlew build` で HTML のレポートを `build/reports/kover/html/` に作ります。カバレッジの下限は決めず、下回っても失敗しません。
- detekt と JaCoCo は使いません。
- 既存のコードは、ktlint の既定（インデントは空白4つ）に合わせて書き直しました。

使い方は[メモ](../notes/kotlin-quality-checks.md)にあります。

## 背景

CI は `./gradlew build`（コンパイルとテスト）だけで Kotlin のコードを検査していました。AI が書いたコードを人間が見る前に、書き方の違反とテストされていないコードを機械で見つけられるようにします。このリポジトリは Kotlin 2.4.21、Spring Boot 4.2.1、JDK 25 を使っています（[infra-0006](infra-0006-jdk-spring-boot-versions.md)）。

## 検討した選択肢

### 静的解析

| 選択肢 | 良い点 | 悪い点 | 結果 |
| --- | --- | --- | --- |
| ktlint | 書き方の規則（インデント、import の順序など）が決まっていて、`ktlintFormat` で自動で直せる。Kotlin の公式のコーディング規約に沿う。安定版が Gradle プラグインとして使える | バグになりやすい書き方（複雑すぎる関数など）は調べない | 採用 |
| detekt | 複雑さや、誤りになりやすい書き方も調べる | 安定版（1.23.8）は、Kotlin 2.4 に対応しているか確かめられていない。2.x は alpha 版（2.0.0-alpha.8）しかない。自動で直せる範囲が狭く、AI が直すのに手間がかかる | 不採用 |
| 両方 | 調べる範囲が最も広い | 設定と更新の手間が2倍になる。まだコードがほとんどなく、効果が小さい | 不採用 |

### カバレッジ

| 選択肢 | 良い点 | 悪い点 | 結果 |
| --- | --- | --- | --- |
| Kover | JetBrains 製で、Kotlin 専用。Kotlin のコードの行や分岐を正しく数える。プラグインを入れるだけで動く | Kotlin 以外（Java）のコードの扱いは JaCoCo ほど使われていない | 採用 |
| JaCoCo | 広く使われている。Spring Boot の例も多い | Kotlin が生成するコード（data class の関数など）が、数に混ざることがある | 不採用 |

## 影響

- Spring Boot の依存関係の管理（`io.spring.dependency-management`）が、ktlint 内部の Kotlin のバージョンを 2.4.21 に上書きし、ktlint が起動しなくなります（`Extensions storage is not registered`）。そのため `build.gradle.kts` で、ktlint の設定だけ Kotlin のバージョンを 2.2.21 に戻しています。ktlint 1.8.0 を更新するときは、この値も確かめる必要があります。
- 既存のコードの、インデントなどが変わりました（動作は変わりません）。
- `./gradlew build` の実行が、数秒長くなります。
- 静的解析の範囲は書き方だけです。バグになりやすい書き方は検査しません。

## 見直す条件

- **detekt の安定版が Kotlin 2.4 に対応したとき**: 複雑さなどを調べるために、detekt の追加を検討します。
- **コードが増え、カバレッジの下限を決めたいとき**: Kover の `koverVerify` に下限を設定する形を検討します。
