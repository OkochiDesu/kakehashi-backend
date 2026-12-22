# .github/

CI/CD と、「Issue に『Issue_Workflows実行依頼』ラベルを付けると Claude Code が実装して PR を作る」自動化の定義一式。

```
.github/
├── workflows/                 GitHub Actions のワークフロー本体
│   ├── ai-implement.yml         Issue → Claude Code → PR の自動化
│   ├── ai-review.yml            CI が成功した PR を Claude がレビューする
│   ├── review-submitted.yml     レビューの送信を ai-fix.yml に知らせる
│   ├── ai-fix.yml               PR の指摘を Claude が直し、返信する
│   ├── pr-conflict-scan.yml     main と競合した PR を探す。AI が作った PR は ai-resolve-conflict.yml に解消を頼み、ほかは知らせる
│   ├── ai-resolve-conflict.yml  解消を頼まれた PR の競合を Claude が解消する
│   ├── ci.yml                   すべての PR で、スクリプト、ワークフロー、文書を検査する
│   ├── human-tasks.yml          PR の本文の「マージ前に人間がすること」が終わるまで失敗する
│   ├── pr-ready.yml             人間がレビューしてよい PR に「PR_確認待ち」ラベルを付ける
│   ├── report-failures.yml      main で失敗したワークフローがあれば、毎日 Issue を作る
│   ├── codeql-issues.yml        CodeQL のアラートごとに、毎日 Issue を作る
│   ├── label-new-issue.yml      人間が登録した Issue を「Issue_作成中」にする
│   ├── sync-labels.yml          GitHub のラベルを labels.yml の一覧に合わせる
│   ├── project-map.yml          main に入るたびに、構成の地図を作り直して公開する
│   └── toolchain-check.yml      開発環境定義（mise/devcontainer）のCI
├── actionlint.yaml            ワークフローの検査で、対象から外すもの
├── labels.yml                 リポジトリのラベルの一覧（sync-labels.yml が GitHub に合わせる）
├── dependabot.yml             外部の Action と Gradle の依存関係の更新を月1回調べる設定
├── followup-issue.md          自動実装が後で対応すべきことを Issue にするときの形式
├── pull_request_template.md   PR の本文のひな形
├── actions/setup-toolchain/   ワークフローが共有する「JDKを入れる」処理（composite action）
├── scripts/                   ワークフローが呼び出すシェルスクリプト（ワークフローごとにフォルダを分ける）
└── ISSUE_TEMPLATE/ai-task.yml  AI に作業を頼むときのIssueフォーム
```

詳しくはサブフォルダの README を参照してください。

- [workflows/README.md](workflows/README.md)
- [actions/setup-toolchain/README.md](actions/setup-toolchain/README.md)
- [scripts/README.md](scripts/README.md)
- [ISSUE_TEMPLATE/README.md](ISSUE_TEMPLATE/README.md)

## このフォルダ内のファイルの関係

```mermaid
flowchart LR
    T["ISSUE_TEMPLATE/ai-task.yml\n（Issue作成フォーム）"] --> I["Issue"]
    I --> W1["workflows/ai-implement.yml"]
    W1 -->|使う| A["actions/setup-toolchain\n（mise.toml の JDK を入れる）"]
    W2["workflows/toolchain-check.yml"] --> A
    W3["workflows/ci.yml"] --> A
    W4["workflows/ai-fix.yml"] --> A
    W5["workflows/ai-resolve-conflict.yml"] --> A
```

## 自動実行できるユーザー

### ai-implement.yml

起動できるのは、リポジトリの持ち主だけです。ワークフローの `if` で、「Issue_Workflows実行依頼」ラベルを付けた人（手動のときは実行した人）を確かめています。

- ほかの人がラベルを付けても動きません。ほかの人や AI が作った Issue も、持ち主がラベルを付けると動きます。付ける前に、Issue の本文に Claude への不審な指示がないか確かめてください。
- Issue を作れる人も、リポジトリの設定で招待した人だけに制限しています（[設定の場所](../docs/notes/repository-access.md)）。

### ai-review.yml

CI が成功すると自動で動きます。対象は、リポジトリの持ち主か `kakehashi-ai[bot]` が push した PR だけです。手動で起動できるのは、リポジトリの持ち主だけです。

### ai-fix.yml

リポジトリの持ち主か `kakehashi-reviewer[bot]` が、PR にレビューを書くと動きます。ほかの人が書いても動かず、その文章は Claude に渡りません。手動で起動できるのは、リポジトリの持ち主だけです。

### pr-conflict-scan.yml と ai-resolve-conflict.yml

`pr-conflict-scan.yml` は、`main` への push と、このリポジトリのブランチから作った PR の CI の開始で、自動で動きます。Claude が競合を解消するのは、`kakehashi-ai[bot]` が作り、設定を変えず、今の版の CI をリポジトリの持ち主か `kakehashi-ai[bot]` が始めた PR だけです。ほかの PR には、ラベルとコメントで知らせるだけで、Claude は動きません。手動で起動できるのは、リポジトリの持ち主だけです。

`ai-resolve-conflict.yml` は、`pr-conflict-scan.yml` が送るイベントでだけ動きます。ほかの人や App が送ったイベントでは動きません。
