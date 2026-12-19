# .github/

CI/CD と、「Issue を登録すると Claude Code が実装して PR を作る」自動化の定義一式。

```
.github/
├── workflows/                 GitHub Actions のワークフロー本体
│   ├── ai-implement.yml         Issue → Claude Code → PR の自動化
│   └── toolchain-check.yml      開発環境定義（mise/devcontainer）のCI
├── actions/setup-toolchain/   上記2ワークフローが共有する「JDKを入れる」処理
└── ISSUE_TEMPLATE/ai-task.yml  AI に作業を頼むときのIssueフォーム
```

詳しくはサブフォルダの README を参照してください。

- [workflows/README.md](workflows/README.md)
- [actions/README.md](actions/README.md)
- [ISSUE_TEMPLATE/README.md](ISSUE_TEMPLATE/README.md)

## このフォルダ内のファイルの関係

```mermaid
flowchart LR
    T["ISSUE_TEMPLATE/ai-task.yml\n（Issue作成フォーム）"] --> I["Issue"]
    I --> W1["workflows/ai-implement.yml"]
    W1 -->|使う| A["actions/setup-toolchain\n（※現状はtoolchain-checkのみが使用）"]
    W2["workflows/toolchain-check.yml"] --> A
```

## 自動実行できるユーザー

このリポジトリは現在 private で、Issue を作れるのは招待されたコラボレーターだけです。そのため、許可ユーザーの一覧は持たず、`ai-implement.yml` は作成された Issue すべてを対象にします。public に戻す場合は誰でも Issue を作れるようになるため、先に [../docs/TODO.md](../docs/TODO.md) の「public に戻す場合の注意点」を確認してください。
