# infra-0003: DB を使うテストの DB は、Testcontainers でテストの実行時に起動する

- 状態: 承認
- 日付: 2026-12-20

## 決めたこと

DB を使うテストでは、テストコードから Testcontainers を使って DB のコンテナを起動します。手元の devcontainer と GitHub Actions の両方で、同じ方法を使います。

使う DB の種類は、この ADR では決めません。別に決めます。

## 背景

Kotlin のコードを書き始める前に、DB を使うテストを手元の devcontainer と GitHub Actions の両方で動かせるようにする必要があります。devcontainer には docker-in-docker の feature が入っていて、コンテナの中で Docker を使えます。GitHub Actions の `ubuntu-latest` でも Docker を使えます。

## 検討した選択肢

| 選択肢 | 良い点 | 悪い点 | 結果 |
| --- | --- | --- | --- |
| Testcontainers | 手元と CI で同じ DB の実物を使える。事前の起動手順が要らず、テストごとに空の DB を用意しやすい。devcontainer に docker-in-docker があり、追加の設定が少ない | Docker が使えない環境ではテストが動かない。イメージの取得とコンテナの起動で、テストの時間が増える | 採用 |
| compose などで DB を別に起動する | 仕組みが単純で、手元で DB の中身を直接見やすい | テストの前に DB を起動する手順が要る。CI では `services` を使うため `.github/` の変更が要り、手元と CI で定義が二重になる | 不採用 |
| H2 などの組み込み DB | Docker が要らず、速い | 本番の DB と動作が違い、SQL の差やバージョン差を見逃す。本番の DB が決まった後に、テストの前提が崩れるおそれがある | 不採用 |

## 影響

- Docker が使えない環境では、DB を使うテストが動きません。
- イメージの取得とコンテナの起動の分だけ、テストの時間が増えます。
- devcontainer と GitHub Actions で DB のコンテナが起動することは、未確認です。Kotlin のコードを書く前に確認します（[TODO.md](../TODO.md)）。

## 見直す条件

- devcontainer か GitHub Actions で、DB のコンテナが起動しないと分かったとき
- テストの時間が増えて、開発に支障が出たとき
