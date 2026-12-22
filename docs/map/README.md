# map（構成の地図）

GitHub の設定、CI、ワークフロー、Claude Code、アプリの関係を、1枚で見られる地図です。初めて参加する人が、全体をつかむために使います。

**見る場所: <https://okochidesu.github.io/kakehashi-backend/>**

`main` にマージするたびに、[project-map.yml](../../.github/workflows/project-map.yml) が作り直して公開します。人間が図を直す必要はありません。理由は [infra-0019](../adr/infra-0019-project-map-pages.md) にあります。

## 使い方

- 上の図は、仕事の流れです。「頼んでから PR ができるまで」などを選ぶと、人間、GitHub の自動処理、Claude の誰が何をするかが、順番に出ます。
- 下の一覧から部品を選ぶと、つながっている部品に黄色が付き、説明が出ます。名前や説明の言葉で探せます。

## 地図の中身の出どころ

| 地図に出るもの | 出どころ |
| --- | --- |
| ワークフロー、シェル、Claude Code の設定、クラス、文書の一覧 | Git に登録したファイル。足せば、次のマージで地図に出る |
| 説明、目的、全体の流れ | ファイルの先頭のコメント（[シェル](../rules/shell-script.md)と[ワークフロー](../rules/workflow.md)のひな形）、文書の最初の段落 |
| 部品のつながり | ワークフローの YAML、シェルの中の呼び出し、Kotlin の `import` |
| 必須の検査、必要な承認の数 | GitHub の `main` の保護の設定 |
| 上のどれにもないもの（人間の役割、道順、コメントを書けないファイルの説明） | [extra.json](extra.json) に手で書く |

道順（`routes`）の担当は、手順が指す部品（`at`）から、次の順で決まります。

1. グループ（`group`）が「人間」なら、人間（`human`）
2. 区画（`region`）が `claude` なら、Claude（`claude`）
3. それ以外は、GitHub の自動処理（`auto`）

違う担当にするときは、その手順に `"lane"` を書きます（`human`、`auto`、`claude`）。

`extra.json` が指すファイルの名前を変えたり消したりすると、PR の CI が失敗し、直す名前が表示されます。

## アーキテクチャを決めたとき

スタイルとパターンはまだ決めていないので、地図には「未検討」と出ます。決めたら、`extra.json` の `architecture` に書きます。クラスが層ごとに分かれて出ます。次は書き方の例で、決めた内容ではありません。

```json
"architecture": {
  "style": "ヘキサゴナルアーキテクチャ",
  "pattern": "トランザクションスクリプト",
  "doc": "docs/adr/impl-0003-example.md",
  "layers": [
    { "name": "アプリケーション", "packages": ["application"], "summary": "ユースケースごとの処理" },
    { "name": "アダプター", "packages": ["adapter"], "summary": "HTTP と DB の出入り口" }
  ]
}
```

`packages` には、`com.kakehashi` より下のパッケージの名前を書きます。どの層にも入らないクラスは「動くもの」に出ます。

## 手元で見る

[index.html](index.html) は地図の元で、データが入っていないので、そのまま開いても地図は出ません。次のコマンドで作り、`build/map/index.html` をブラウザで開きます。

```bash
mise x yq@latest -- bash .github/scripts/project-map/build-map.sh build/map
```
