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
    A[人間: Issueを登録] --> D
    D["Claude Code が実装\n（ファイルの作成・編集のみ）"]
    D --> E{ファイルの変更はあった?}
    E -- いいえ --> F[Issueにコメントして終了]
    E -- はい --> G[コミットしてpush]
    G --> H[PRを作成]
    H --> I[人間: PRをレビュー・マージ]
    D --> J{確認が必要な点が\nある?}
    J -- はい --> K[フォローアップIssueを自動作成]
    J -- いいえ --> L[何もしない]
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

## 開発環境

JDK のバージョンは [mise.toml](mise.toml) で定義し、手元の devcontainer と GitHub Actions の両方がこれを参照します（詳細: [.devcontainer/README.md](.devcontainer/README.md)）。
