# 競合の解消（pr-conflict-scan.yml と ai-resolve-conflict.yml）

`main` と競合した PR を探す [pr-conflict-scan.yml](../../.github/workflows/pr-conflict-scan.yml) と、Claude が解消する [ai-resolve-conflict.yml](../../.github/workflows/ai-resolve-conflict.yml) の、流れと設計の理由です。

```mermaid
flowchart TD
    MP(["main への push"]) --> S{"pr-conflict-scan.yml\nジョブ: scan\n(PR へのラベルとコメント)\n競合している PR は?"}
    CIR(["PR の CI（ci.yml）が始まる"]) --> S
    M(["手動実行(pr_number指定)"]) --> S
    S -- "競合していない" --> Clear["ラベル「PR_競合あり」があれば外す"]
    S -- "人間が作った PR、設定を変える PR、\nほかの人が push した版" --> Notice["ラベルを付け、\n理由をコメントに書く"]
    S -- "Dependabot の PR、\nラベルが付いた AI の PR" --> Skip(["何もしない"])
    S -- "AI が作った PR" --> Q["ジョブ: request（PR ごと）\nイベント ai-resolve-conflict を送る\n(PR の番号、版、ブランチ、main の版)"]
    Q -. "repository_dispatch" .-> PP["ai-resolve-conflict.yml\nジョブ: prepare\nイベントの中身を確かめ、\nClaude を動かす列を決める"]
    PP --> R["ジョブ: resolve\n(読み取りのみ)\nmain を取り込み、\nClaude が競合を解消する"]
    R -->|解消した結果のファイルだけを渡す| P["ジョブ: publish\n(kakehashi-ai の権限で書き込む)\n※Claudeは動かさない\n検査して push し、PR に知らせる"]
    P --> CI(["CI → ai-review.yml"])
    P -.解消できなかった.-> Fail["ラベルを付け、\n理由をコメントに書く"]
```

PR が `main` と競合すると、マージできなくなります（[ADR infra-0011](../adr/infra-0011-ai-resolve-conflict.md)）。競合を探す `pr-conflict-scan.yml` と、Claude が解消する `ai-resolve-conflict.yml` は、イベント（`repository_dispatch`）だけでつながります（[ADR infra-0015](../adr/infra-0015-resolve-conflict-dispatch.md)）。

| PR | すること |
| --- | --- |
| `kakehashi-ai[bot]` が作り、設定（`.github/`、`.claude/`、`.githooks/`、`.devcontainer/`、`CLAUDE.md`、`mise.toml`）を変えず、今の版をリポジトリの持ち主か `kakehashi-ai[bot]` が push した PR | Claude が `main` を取り込んで競合を解消し、`main` を取り込むコミット（merge のコミット）を push する。解消した内容を PR のコメントに書く |
| 人間が作った PR、設定を変える PR、今の版をほかの人が push した PR | ラベル「PR_競合あり」を付け、AI が解消しない理由をコメントに書く |
| Dependabot の PR | 何もしない。Dependabot が自分で rebase する |

AI が解消できなかったとき（Claude が解消できないと答えた、競合の印が残っていた、設定のファイルを書き換えていた、push が拒否された、途中で止まった）も、ラベル「PR_競合あり」を付け、理由をコメントに書きます。そのラベルが付いている間は、`main` が進んでも自動ではやり直しません。やり直すときは、Actions の「PR - Conflict scan」の「Run workflow」に PR の番号を入力します。競合がなくなると、ラベルは外れます。

## 設計上のポイント（人間向け）

- **探す処理と解消する処理を、イベントだけでつなぐ。** claude-code-action は、`main` への push をきっかけにした実行に対応していません（`Unsupported event type: push` で止まる）。`repository_dispatch` には対応しているので、探す側が PR ごとにイベントを送り、解消する側はそのイベントで動きます。2つのワークフローが共有するのは、イベントの名前（`ai-resolve-conflict`）と中身（`pr`、`sha`、`branch`、`main`）とラベルの名前だけです。食い違いは `test-pr-conflict-scan.sh` が見つけます。
- **解消する側は、PR を選び直さない。** どの PR を解消させるかは、探す側だけが決めます。解消する側は、イベントの中身の形を確かめるだけです。受け付けるのは、このリポジトリのワークフローが標準のトークンで送ったイベント（送った人が `github-actions[bot]`）だけです。`repository_dispatch` を送れるのは、リポジトリに書き込める人と App だけです。Claude が動くジョブのトークンは読み取りだけなので、Claude はイベントを送れません。
- **`main` への push のたびに、開いている PR をすべて調べる。** 競合は、ほとんどが `main` が進んだときに起きるためです。競合を知らせる Action（[actions-label-merge-conflict](https://github.com/eps1lon/actions-label-merge-conflict) など）も、同じきっかけを勧めています。PR への push で競合が生まれたとき、競合が解消したときのために、PR の CI の開始でも、その PR だけを調べます。
- **GitHub が競合を計算し終えるのを待つ。** 競合しているかは、問い合わせを受けてから GitHub が計算するので、初めは分からないことがあります。10秒おきに6回まで調べ直し、それでも分からなければ、次のきっかけで調べ直します。
- **rebase ではなく merge で取り込む。** rebase は強制 push が必要で、コミットが作り直されるので、行への指摘が古い版のものになります。merge なら、今までのコミットと指摘が残り、解消した内容が1つのコミットで見られます。
- **競合を知らせるのは、専用のラベルにする。** 競合した PR にラベルを付け、解消したら外すのは、Kubernetes の `needs-rebase` などで広く使われているやり方です。「PR_AI対応不可」は CI の失敗を直さなかったことを表し、CI が成功すると外れるので、分けます。
- **解消できなかった PR は、自動ではやり直さない。** 解消できない競合は、`main` が進んでも解消できないことが多く、そのたびに Claude の利用枠を使うためです。
- **今の版を push した人を確かめる。** Claude は PR の版のファイルを読み、`./gradlew build` でビルドスクリプトを実行します。そのジョブには Claude のトークンがあるので、今の版の CI を始めた人が、リポジトリの持ち主か `kakehashi-ai[bot]` のときだけ解消させます。`ai-review.yml` と `ai-fix.yml` が CI の後に動く条件と同じです。
- **Claude には書き込みをさせない。** `ai-implement.yml` と同じ守り方です。push の前に、競合の印が残っていないこと、設定のファイルが `main` の版と同じこと（Claude が書き換えていないこと）を確かめます。
- **`.github/workflows/` の変更を取り込むと、push が拒否されることがある。** `kakehashi-ai` には workflows の権限を渡していないためです。権限を足すと、`kakehashi-ai` のトークンでワークフローを書き換えられるようになるので、足さずに、拒否されたら人間に知らせます。
- **探す側は全体で1つずつ、解消する側は PR ごとに1つずつ動かす。** ラベルの付け外しが重ならず、同じ PR を二重に解消しないためです。同じ PR への依頼が順番を待つ間に、前の実行の push などで PR が進んでいれば、解消する側は Claude を動かさずに終えます。Claude を動かす `resolve` は、自動実装と自動修正と合わせて、`CLAUDE_MAX_PARALLEL` の件数まで同時に動きます。
- **Claude は auto mode で動かす。** `ai-fix.yml` と同じ理由です（[infra-0016](../adr/infra-0016-claude-permission-mode-auto.md)）。
- **解消している間に新しい push があれば、上書きせずに止める。** 新しい版の CI が始まると、もう一度調べます。
