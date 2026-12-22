# Kotlin の静的解析とカバレッジ

最後に確認した日: 2026-12-22

Kotlin のコードの書き方を ktlint で、テストが通ったコードの量を Kover で、コードの構造を ArchUnit で調べます。すべて `./gradlew build` の中で動きます。選んだ理由は [ADR](../adr/README.md) の impl-0001（ktlint と Kover）と impl-0002（ArchUnit）にあります。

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

## 構造の規則（ArchUnit）

コードの構造の規則は、`src/test/kotlin/com/kakehashi/ArchitectureTests.kt` にあります。通常のテストなので、`./gradlew build` か `./gradlew test` で動き、違反があると失敗します。対象は `com.kakehashi` の下の本番のクラスです（テストのクラスは調べません）。

| 規則 | 内容 |
| --- | --- |
| `packagesHaveNoCycles` | `com.kakehashi` の下のパッケージどうし（入れ子も含め、1つずつ比べる）が、循環して依存しない |
| `noFieldInjection` | フィールドへの注入（`@Autowired` など）を使わない |
| `noStandardStreams` | `System.out`、`System.err`、`println` を使わない |

層（controller、service など）の規則は、パッケージの構成を決めてから足します。

### 違反を直す方法

テストの失敗メッセージに、違反したクラスと行が表示されます。

- 循環: 循環している2つのパッケージの、どちらかの依存をなくす。共通で使うものは、別のパッケージに出す。
- フィールドへの注入: `@Autowired lateinit var` をやめ、コンストラクタの引数で受け取る（`class Foo(private val bar: Bar)`）。
- 標準出力: `println` などを、ロガー（SLF4J の `LoggerFactory.getLogger`）に替える。

### 規則を足す方法

1. `ArchitectureTests.kt` に、`@ArchTest val 規則の名前: ArchRule = ...` を足す。ArchUnit が用意している規則は `GeneralCodingRules` にある。自分で作るときは `noClasses()` や `classes()` から書く。
2. 調べる対象（クラス、フィールドなど）がまだない規則にだけ、`.allowEmptyShould(true)` を付ける。付けないと、対象が0件のときにテストが失敗する。対象があるのに付けると、パッケージの名前を間違えても失敗せず、気づけなくなる。
3. 手元で、違反するコードを置いて `./gradlew test` が失敗することを確かめる。確かめたら、違反のコードを消す。
4. この表に規則を書く。

## つまずいた点

- ktlint が `Extensions storage is not registered` で失敗するとき: Spring Boot の依存関係の管理が、ktlint 内部の Kotlin のバージョンを上書きしている。`build.gradle.kts` の `configurations.matching { it.name.startsWith("ktlint") }` で戻している。ktlint のバージョンを上げたら、この Kotlin のバージョン（ktlint が使う版）も合わせる。
- `build.gradle.kts` も ktlint の対象。インデントは空白4つにする。
