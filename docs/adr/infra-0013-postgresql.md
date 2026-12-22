# infra-0013: DB は PostgreSQL を使う

- 状態: 承認
- 日付: 2026-12-22

## 決めたこと

このアプリの DB には PostgreSQL を使います。DB を使うテストでは、[infra-0003](infra-0003-testcontainers.md) のとおり Testcontainers で PostgreSQL のコンテナを起動します。infra-0003 の判断は変えません。infra-0003 で決めなかった「DB の種類」を、この ADR で決めます。

テストでは、`build.gradle.kts` の `testImplementation` に Testcontainers の PostgreSQL モジュールを、`testRuntimeOnly` に PostgreSQL の JDBC ドライバを加えます。アプリの実行時の依存（`implementation`）は変えません。

## 背景

DB を使う機能を作る前に、テストで使う DB の種類を決める必要があります。テストの DB は本番と同じ種類にするのが望ましく（infra-0003 で H2 を使わなかった理由）、本番では PostgreSQL を使う想定です。

## 検討した選択肢

| 選択肢 | 良い点 | 悪い点 | 結果 |
| --- | --- | --- | --- |
| PostgreSQL | 本番で使う想定の DB と、テストの DB が同じになる。Testcontainers に専用のモジュールがある | 本番で別の DB を使うことになった場合は、テストも変える必要がある | 採用 |
| MySQL | Testcontainers に専用のモジュールがある | 本番で使う想定ではないため、テストの DB が本番と違う | 不採用 |

## 影響

- DB を使うテストで、PostgreSQL のイメージの取得とコンテナの起動が必要です。Docker が使えない環境では動きません。
- DB につなぐライブラリとスキーマの変更の管理は、この ADR では決めません。DB を使う機能を作るときに決めます。
- テストの動かし方と、Docker が動いていないときの対処は [notes](../notes/postgresql-testcontainers.md) にあります。

## 見直す条件

- 本番で PostgreSQL 以外の DB を使うことになったとき
