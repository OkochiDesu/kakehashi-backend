# infra-0014: 自動修正と競合の解消では、claude-code-action の PR の信用の確認（restrict_untrusted_prs）を止め、自分のスクリプトの確認だけで動かす

- 状態: 承認
- 日付: 2026-12-22

## 決めたこと

自動修正（`ai-fix.yml`）と競合の解消（`ai-resolve-conflict.yml`）では、claude-code-action に `restrict_untrusted_prs: "false"` を指定します。PR を信用してよいかは、action ではなく、前のジョブのスクリプトだけで確かめます。fork の PR は、今までどおり受け付けません。止めているのは、前のジョブのスクリプト（`select-findings.sh` と `scan-conflicts.sh`）の `isCrossRepository` の確認と、ワークフローの `head_repository.full_name` の条件です。

```mermaid
flowchart TD
    A["PR に指摘、CI の失敗、main との競合"] --> B{"前のジョブのスクリプトが確かめる<br/>（ai-fix の select、ai-resolve-conflict の scan）"}
    B -- "fork の PR" --> X["動かさない"]
    B -- "kakehashi-ai が作った PR ではない<br/>設定を変える PR" --> Y["動かさず、人間に理由を知らせる"]
    B -- "kakehashi-ai が作り、設定を変えない PR" --> C["claude-code-action を動かす"]
    C --> D{"restrict_untrusted_prs"}
    D -- "true（今までの既定）" --> E["作成者の権限を確かめられず、信用できない PR として扱う<br/>./gradlew の実行とファイルの書き換えが拒否される"]
    E --> F["直せずに「確認させてください」と返す"]
    D -- "false（この ADR）" --> G["Claude がファイルを直し、./gradlew build で確かめる"]
    G --> H["トークンの検査をしてから、後のジョブが push する"]
```

競合の解消は、このほかに、今の版の CI を始めたのが持ち主か `kakehashi-ai[bot]` かも確かめます（[infra-0011](infra-0011-ai-resolve-conflict.md)）。

## 背景

自動修正は、GitHub Actions 上でファイルを1回も書き換えられていませんでした。#61、#62、#71 で、指摘を直そうとしても「書き込みが許可されなかった」と返していました。

実行の記録から、次のことが分かりました。

- claude-code-action が「PR の作成者が書き込みの権限を持つと確かめられないので、チェックアウトしたコードを実行するコマンドを拒否する」と警告していた。
- action が、`./gradlew`、`gradle`、`java` など50件の Bash のコマンドを、禁止の一覧に足していた。
- Edit で `docs/TODO.md` を書き換えることと、Bash で `./gradlew` を実行することが拒否されていた。

PR の作成者は `kakehashi-ai[bot]`（GitHub App）です。App はリポジトリの協力者にならないので、action は書き込みの権限を確かめられません。自動実装は PR ではなく Issue から動くので、この確認を受けません。

## 検討した選択肢

| 選択肢 | 良い点 | 悪い点 | 結果 |
| --- | --- | --- | --- |
| `restrict_untrusted_prs` を止め、自分のスクリプトの確認だけにする | 自動修正と競合の解消が、ファイルを直し、ビルドで確かめられる | action の確認が1つ減る。スクリプトの確認に誤りがあると、防げない | 採用 |
| 今のままにする | 変更がいらない | 自動修正と競合の解消が、ファイルを直せない。人間か手元の Claude Code が毎回直すことになる | 不採用 |
| PR を人間のアカウントで作る | action が作成者の権限を確かめられる | AI の作業は `kakehashi-ai[bot]` で行う決まり（[infra-0002](infra-0002-github-app.md)）に反する。人間が作った PR は自動修正の対象外になる | 不採用 |

## 影響

- 自動修正と競合の解消で、PR の版のコード（ビルドのスクリプトなど）が、Claude のトークンがあるジョブで実行されます。自動実装でも同じコードを `./gradlew build` で実行しているので、危険の大きさは自動実装と同じです。
- PR の版の `.claude/` と `CLAUDE.md` が使われます。今までは、action が main の版に戻していました。設定を変える PR は対象にしないので、PR の版の設定は、どれも main に入ったことのあるものです。ただし、自動修正では、PR のブランチを作った後に main で変わった設定（足された hook、変わったルールなど）は使われません。競合の解消では、main を取り込んだ後の版を使うので、main の今の設定が使われます。
- 自動修正は、今の版を push した人を確かめていません。このリポジトリに push できるのは、持ち主と、書き込みの権限を渡した App だけなので、同じリポジトリのブランチの版は信用します。

## 見直す条件

- リポジトリに協力者を加えるとき。持ち主と App のほかにも push できる人が増えるので、自動修正でも、今の版を push した人を確かめる必要がある
- claude-code-action が、GitHub App が作った PR の権限を確かめられるようになったとき
