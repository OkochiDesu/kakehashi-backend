# .github/actions/setup-toolchain/

GitHub Actions の実行環境に、[../../../mise.toml](../../../mise.toml) に書かれたバージョンの JDK を入れる composite action。[.devcontainer/post-create.sh](../../../.devcontainer/post-create.sh) が手元の環境でやっていることと、同じ定義（`mise.toml`）を使ってCI側でも揃えます。

```mermaid
flowchart LR
    M["mise.toml\n(java = temurin-21)"] --> A["jdx/mise-action@v4\nでmiseを実行"]
    A --> B["java -versionを表示\n(ログ確認用)"]
```

現在これを呼び出しているのは [toolchain-check.yml](../../workflows/README.md) の `actions-toolchain` ジョブのみです。`ai-implement.yml` はこのactionを使わず、`checkout` した後すぐ `gh`/`git` を使うだけなので、JDKのセットアップは行っていません（Claude Codeの実装ステップでもJDKは前提にしていません）。
