# infra-0006: JDK は最新の LTS（Temurin 25）にし、Spring Boot は最新の安定版（4.2.1）から始める

- 状態: 承認
- 日付: 2026-12-21

## 決めたこと

| 対象 | 版 | 決め方 |
| --- | --- | --- |
| JDK | Eclipse Temurin 25 | 最新の LTS を使う |
| Spring Boot | 4.2.1 | 最新の安定版から始め、サポートが切れる前に上げる |
| Kotlin | 2.4.21 | Spring Boot が管理する版に合わせる |
| Gradle | 9.9.4（Kotlin DSL） | 最新の安定版。Gradle Wrapper で固定する |

## 背景

アプリの雛形を Spring Initializr で作るにあたり、版を決める必要があった。リポジトリの持ち主の希望は、サポート期限ができるだけ遠い版を選ぶこと。

2026-12-21 に公式の情報で確かめた内容は次のとおり。

- JDK: Adoptium の API で、最新の LTS は 25、最新の版は 27。Temurin 25 のサポートは、Adoptium の説明で「少なくとも 2033年9月まで」。次の LTS は 29 で、2027年9月の予定（Oracle のロードマップ）
- Spring Boot: Spring の API で、4.2 系の無償サポートは 2027-12-31 まで、4.1 系は 2027-07-31 まで、4.0 系は 2026-12-31 まで。Spring Initializr の既定は 4.2.1
- Kotlin と Gradle: Spring Initializr で Kotlin と Gradle（Kotlin DSL）の雛形を作ると、Kotlin 2.4.21、Gradle 9.9.4 になる。Kotlin の最新は 2.5.0、Gradle の最新は 9.9.4

## 検討した選択肢

**JDK**

- **25（採用）**: 最新の LTS で、サポートが最も長い。Gradle は 9.1.0 から 25 に対応している
- **21（今の `mise.toml` の版）**: LTS だが、25 より2年古い。新しく始めるのに選ぶ理由がない
- **27**: 最新だが LTS ではなく、半年でサポートが終わる

**Spring Boot**

- **4.2.1（採用）**: 無償サポートが最も長い
- **4.1 系や 4.0 系**: 無償サポートが 4.2 系より早く終わる。4.0 系は今月で終わる

Spring Boot のオープンソース版には LTS がない。どの版を選んでも、約1年ごとに上げる必要がある。

**Kotlin**

- **2.4.21（採用）**: Spring Boot 4.2.1 が管理する版で、Spring Boot と組み合わせて試験されている
- **2.5.0**: 最新だが、Spring Boot 4.2.1 の管理する版ではない。上げるときは Spring Boot の版と一緒に上げる

## 影響

- Spring Boot の無償サポートは 2027-12-31 で終わる。それまでに、次の版に上げる作業が要る
- JDK 25 は、次の LTS（29）が出た後も、少なくとも 2033年9月まで使える
- Kotlin は最新の版ではない。Kotlin の新しい機能を使いたくなっても、Spring Boot を上げるまで待つ
- 手元（devcontainer）と GitHub Actions の JDK は `mise.toml` で1か所に決めているので、両方が 25 になる

## 見直す条件

- Spring Boot の新しいマイナー版が出たとき、または今の版の無償サポートの終わりが近づいたとき
- 次の JDK の LTS（29、2027年9月の予定）が出て、Spring Boot と Gradle が対応したとき
