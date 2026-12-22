# PostgreSQL を使うテストの動かし方

最後に確認した日: 2026-12-22

DB を使うテストは、Testcontainers で PostgreSQL のコンテナを起動して動かします。選んだ理由は [ADR](../adr/README.md) の infra-0003 と infra-0013 にあります。

## 動かし方

Docker が動いている状態で、次のコマンドを実行します。

| やりたいこと | コマンド |
| --- | --- |
| すべて行う（CI と同じ） | `./gradlew build` |
| 接続のテストだけ動かす | `./gradlew test --tests 'com.kakehashi.PostgresConnectionTests'` |

- テストは `src/test/kotlin/com/kakehashi/PostgresConnectionTests.kt` にあります。PostgreSQL のコンテナを起動し、JDBC で `SELECT 1` を実行します。
- 初めて動かすときは、`postgres:17-alpine` のイメージを取得するため、時間がかかります。
- 手元の devcontainer には docker-in-docker が入っているので、追加の設定は要りません。devcontainer 内での実行は未確認です（マージの前に確かめる）。

## Docker が動いていないときのエラーと対処

Docker が使えないと、DB を使うテストだけが失敗します。DB を使わないテスト（`HealthEndpointTests` など）は成功します。

| エラー | 原因 | 対処 |
| --- | --- | --- |
| `Could not find a valid Docker environment` | Docker のデーモンが動いていない、または Docker の接続先が見つからない | `docker ps` が成功するか確かめる。失敗するなら Docker を起動する。devcontainer では、コンテナを作り直す（Rebuild Container） |
| `permission denied` で `/var/run/docker.sock` に接続できない | 実行するユーザーが Docker を使う権限を持っていない | ユーザーを `docker` グループに加えて、ログインし直す |

エラーの文言は Testcontainers の版で変わることがあります。上の表は例です。実際に出た文言が違うときは、この表を直してください。

## 依存の置き場

Testcontainers の PostgreSQL モジュールと JDBC ドライバは、`build.gradle.kts` のテストの依存（`testImplementation`、`testRuntimeOnly`）だけに置いています。アプリの実行時の依存（`implementation`）には入れていないので、アプリの起動に DB は要りません。版は Spring Boot の依存関係の管理が決めます。
