# Kotlin の静的解析とカバレッジ

最後に確認した日: 2026-12-22

Kotlin のコードの書き方を ktlint で、テストが通ったコードの量を Kover で調べます。どちらも `./gradlew build` の中で動きます。選んだ理由は [ADR](../adr/README.md) の impl-0001 にあります。

## 手元での実行

| やりたいこと | コマンド |
| --- | --- |
| すべて行う（CI と同じ） | `./gradlew build` |
| 書き方だけ調べる | `./gradlew ktlintCheck` |
| 書き方の違反を自動で直す | `./gradlew ktlintFormat` |
| カバレッジのレポートだけ作る | `./gradlew koverHtmlReport` |

## 違反を直す方法

1. `./gradlew ktlintFormat` を実行する。インデントや import の順序など、直せるものは自動で直る。
2. 直らなかった違反は、`./gradlew ktlintCheck` が `ファイル:行:列 内容` の形で表示する。内容に従って手で直す。
3. `./gradlew ktlintCheck` が成功することを確かめる。

規則は ktlint の既定のままです。直せない理由があるときだけ、`.editorconfig` で規則を外し、理由を ADR に書きます。

## カバレッジのレポート

`./gradlew build` の後に、`build/reports/kover/html/index.html` をブラウザで開きます。テストが通ったクラスと行の割合が見られます。カバレッジの下限は決めていないので、割合が低くても `build` は失敗しません。

## つまずいた点

- ktlint が `Extensions storage is not registered` で失敗するとき: Spring Boot の依存関係の管理が、ktlint 内部の Kotlin のバージョンを上書きしている。`build.gradle.kts` の `configurations.matching { it.name.startsWith("ktlint") }` で戻している。ktlint のバージョンを上げたら、この Kotlin のバージョン（ktlint が使う版）も合わせる。
- `build.gradle.kts` も ktlint の対象。インデントは空白4つにする。
