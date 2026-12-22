# .github/actions/setup-toolchain/

GitHub Actions の実行環境に、[../../../mise.toml](../../../mise.toml) に書かれたバージョンの JDK を入れる composite action。[.devcontainer/post-create.sh](../../../.devcontainer/post-create.sh) が手元の環境でやっていることと、同じ定義（`mise.toml`）を使ってCI側でも揃えます。

```mermaid
flowchart LR
    M["mise.toml\n(java = temurin-25)"] --> A["jdx/mise-action@v5\nでmiseを実行"]
    A --> B["java -versionを表示\n(ログ確認用)"]
```

これを呼び出すのは、次の5つのジョブです（各ワークフローの説明は [workflows/README.md](../../workflows/README.md)）。

| ワークフロー | ジョブ | 使う目的 | `cache` |
| --- | --- | --- | --- |
| `toolchain-check.yml` | `actions-toolchain` | `mise.toml` の JDK が入ることを確かめる | `"true"`（既定） |
| `ci.yml` | `check` | `./gradlew build` でビルドとテストを行う。`gradlew` がないうちは呼ばない | `"true"`（既定） |
| `ai-implement.yml` | `implement` | Claude が `./gradlew build` で変更を確かめる | `"false"` |
| `ai-fix.yml` | `fix` | Claude が `./gradlew build` で変更を確かめる | `"false"` |
| `ai-resolve-conflict.yml` | `resolve` | Claude が `./gradlew build` で、競合を解消した結果を確かめる | `"false"` |

入力 `cache` は、入れた JDK をキャッシュに保存し、次から使うかを決めます。既定は `"true"` です。Claude が動くジョブでは `"false"` にします。Claude は JDK のファイルを書き換えられるので、保存すると、書き換えた JDK をほかのワークフローが使うおそれがあるためです。
