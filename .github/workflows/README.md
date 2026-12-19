# .github/workflows/

GitHub Actions のワークフロー本体。2つあります。

| ワークフロー | トリガー | 役割 |
| --- | --- | --- |
| [ai-implement.yml](ai-implement.yml) | Issue作成 / 手動実行 | Issueの内容をClaude Codeが実装し、PRを作る |
| [toolchain-check.yml](toolchain-check.yml) | `mise.toml`/`.devcontainer/**` を変更するPR | 開発環境の定義が壊れていないか確認する |

## ai-implement.yml

```mermaid
flowchart TD
    Start(["Issueが開かれる\nor 手動実行(issue_number指定)"]) --> B1

    subgraph job1["ジョブ: implement\n(contents/issues: read のみ)"]
        direction TB
        B1["リポジトリを取得する\n(認証情報を残さない)"] --> B2["Issueのtitle/bodyを読み込む"]
        B2 --> B3["Claude Code で実装\n（git commit・push・ghコマンド禁止）"]
        B3 --> B4["変更内容(changes.patch)と\n要約(summary.md)を保存"]
    end

    B4 -->|ファイルだけを渡す| C1

    subgraph job2["ジョブ: publish\n(contents/pull-requests/issues: write)\n※Claudeは動かさない"]
        direction TB
        C1["変更内容と要約を受け取る"] --> C2{"変更はある?"}
        C2 -- なし --> C3["Issueにコメント"]
        C2 -- あり --> C4{".github/ の変更を\n含む?"}
        C4 -- いいえ --> C5["コミットしてpush\n→ PRを作成"]
        C3 --> C6{"「確認したい点」に\n内容がある?"}
        C5 --> C6
        C6 -- はい --> C7["フォローアップIssueを自動作成"]
        C6 -- いいえ --> End1(["終了"])
        C7 --> End1
    end

    C4 -- はい --> Fail
    job1 -.失敗時.-> Fail["ジョブ: notify-failure\n(issues: write)\nIssueに失敗を通知"]
    job2 -.失敗時.-> Fail
```

### 設計上のポイント（人間向け）

- **Claude Code には書き込みできるトークンを渡さない。** `claude-code-action` は受け取ったトークンを Claude の環境変数や git の設定に入れるため、Claude の Bash ツールから読めます。そこで、Claude を動かす `implement` ジョブのトークンは読み取り専用にし、書き込み権限は Claude が動かない `publish` ジョブだけに付けています。`git push` や `gh` の禁止を `curl` などで迂回されても、リポジトリには書き込めません。
- **コミット・push・PR作成・Issueコメントは、すべてスクリプト側（人間が書いた固定ロジック）が行う。** `implement` から `publish` に渡すのは、変更内容と要約のファイルだけです。変更に `.github/` 配下が含まれていれば、push せずに失敗させます。
- **実行者の制限はリポジトリの権限で行う。** private なので、Issue を作れるのは招待したユーザーだけです。加えて `claude-code-action` も、Issue を作成した人に書き込み権限があるかを確認します。
- **Claude の同時実行は1件まで。** `concurrency` で直列化し、Claude Code Pro プランの利用枠を使い切らないようにしています。
- **フォローアップIssueの自動作成。** `.ai/summary.md` の「確認したい点」に書かれた内容（判断できなかったこと・今回対応しなかったこと・範囲外で見つけたバグ）を、`publish` ジョブがawkで抜き出し、中身があれば新しいIssueを起票します。`GITHUB_TOKEN` で作成したIssueはワークフローを起動しないため、自動では次の実装が走りません（人間が内容を見て判断します）。

## toolchain-check.yml

```mermaid
flowchart LR
    PR["mise.toml / .devcontainer/**\nを変更するPR"] --> J1["actions-toolchainジョブ\nsetup-toolchain action が動くか確認"]
    PR --> J2["devcontainer-buildジョブ\nDockerfileから実際にビルドし\njava -versionを確認"]
```

開発環境の定義（JDKバージョンやdevcontainer）を変えたときに、手元の環境が壊れた状態で `main` に入るのを防ぐゲート役です。
