# kakehashi-backend

Kotlin で書くバックエンド。GitHub Issue を起点に Claude Code が実装し、人間が PR をレビュー・マージする開発フローを採用しています。

## ディレクトリ構成

```
.
├── .claude/         Claude Code の共通設定（権限・スキル・hook・スクリプト）
├── .devcontainer/   人間が開発するための VS Code devcontainer 定義
├── .githooks/       git フック（main への直接 push を止める）
├── .github/         CI/CD と、Issue → AI 実装の自動化ワークフロー
├── docs/            TODO・設計判断の記録（ADR）・技術的な備忘録
├── CLAUDE.md        このリポジトリで作業する AI へのルール
└── mise.toml        開発ツール（JDK）のバージョン定義
```

各フォルダの詳細は、それぞれの README を参照してください。

- [.devcontainer/README.md](.devcontainer/README.md)
- [.github/README.md](.github/README.md)
- [docs/README.md](docs/README.md)

## 全体の流れ：Issue から PR まで

```mermaid
flowchart TD
    A["人間: Issue を登録"] -->|自動で始まる| D
    RULE["main の CLAUDE.md と\n.claude/ の設定・スキル"] -.読む.-> D
    D["Claude Code が実装\n（Issue のタイトルと本文を読む。\nファイルの作成・編集のみ）"]
    D --> E{"ファイルの変更は\nあった?"}
    E -- いいえ --> F["元の Issue にコメントして終了"]
    E -- はい --> H["スクリプトがコミットして push し、\nPR を作成"]
    H --> I{"人間: PR を確認"}
    I -- 直してほしい --> M["PR にコメントし、\n手元の Claude Code に頼む"]
    M --> I
    I -- 問題なし --> N["人間: 承認してマージ\n（元の Issue は自動で閉じる）"]
    D --> J{"確認が必要な点が\nある?"}
    J -- いいえ --> L["何もしない"]
    J -- はい --> K["スクリプトが確認用の Issue を作成\n（自動では実装が始まらない）"]
    K --> P{"人間: 対応する?"}
    P -- しない --> Q["人間: Issue を閉じる"]
    P -- する --> R["人間: 決定を本文に書き、\nActions の画面で Issue 番号を指定"]
    R -->|実装が始まる| D
```

- 「Issue を登録する」「PR をマージする」の2点は、現時点では人間が行います。
- Claude Code を動かすジョブには読み取り専用のトークンだけを渡し、`git commit` / `git push` / `gh` コマンドの実行も禁止しています。コミット・push・PR 作成・Issue 操作は、すべて別ジョブのスクリプトが行います（詳細: [.github/workflows/README.md](.github/workflows/README.md)）。
- 実装中に Claude が「判断できなかったこと」「今回は対応しなかったこと」「見つけたバグ」を書き残すと、1件ごとに確認用の Issue が自動で作られ、PR のコメントで知らせます。

### 指摘や依頼を書く場所

| 内容 | 書く場所 | その後の動き |
| --- | --- | --- |
| PR の変更を直してほしい | その PR | 自動では動かない。手元の Claude Code に対応を頼む |
| PR と関係のない改善や、新しい作業 | 新しい Issue | 自動で実装が始まる |
| 確認用の Issue（「要確認:」）への判断 | その Issue の本文（コメントは Claude に渡らない） | Actions の画面で Issue 番号を指定すると、実装が始まる |
| `.github/` の変更 | 手元の Claude Code に頼む | 自動実装では変更できない |

### Issue の本文とコメントの使い分け

Claude に渡るのは、Issue のタイトルと本文だけです。コメントは渡りません。

- **本文**: 決定した内容を書きます。Claude への指示になります。
- **コメント**: 人間同士の議論や、経緯の記録に使います。決まったことは本文に書き写します。

フォームから登録すると、すぐに実装が始まります。登録した後で本文を直しても、動いている実装には反映されません。やり直すときは、Actions の「AI implement from issue」を開き、「Run workflow」で Issue 番号を指定します。前の PR は残るので、不要なら閉じます。

### CLAUDE.md が使われる場所

| 場面 | 使われる `CLAUDE.md` |
| --- | --- |
| 自動実装 | `main` にあるもの。マージ前の変更は反映されない |
| 手元の Claude Code | 手元で開いているブランチのもの |

## 開発環境

JDK のバージョンは [mise.toml](mise.toml) で定義し、手元の devcontainer と GitHub Actions の両方がこれを参照します（詳細: [.devcontainer/README.md](.devcontainer/README.md)）。
