# .github/workflows/

GitHub Actions のワークフロー本体。5つあります。

| ワークフロー | トリガー | 役割 |
| --- | --- | --- |
| [ai-implement.yml](ai-implement.yml) | Issueに「03_Workflows実行依頼」ラベルを付ける / 手動実行 | Issueの内容をClaude Codeが実装し、PRを作る |
| [ai-review.yml](ai-review.yml) | CIの成功 / 手動実行 | PRをClaudeがレビューし、指摘をコメントする |
| [label-new-issue.yml](label-new-issue.yml) | Issue作成 | 人間が登録したIssueを、最初の状態「01_作成中」にする |
| [ci.yml](ci.yml) | すべてのPR / 手動実行 | スクリプト、ワークフロー、文書を検査する |
| [toolchain-check.yml](toolchain-check.yml) | `mise.toml`/`.devcontainer/**` を変更するPR | 開発環境の定義が壊れていないか確認する |

## ai-implement.yml

```mermaid
flowchart TD
    Start(["「03_Workflows実行依頼」ラベルが付く\nor 手動実行(issue_number指定)"]) --> B0{"起動できる人?"}
    B0 -- はい --> A0{"ジョブ: start\n(issues: write)\n開いている PR がなく、\n1分以内にラベルが\n外されていない?"}
    A0 -- いいえ --> Skip
    A0 -- はい --> A1["ラベルを「04_Workflows実行中」にする"]
    A1 --> B1
    B0 -- いいえ --> Skip(["動かさない"])

    subgraph job1["ジョブ: implement\n(contents/issues: read のみ)"]
        direction TB
        B1["リポジトリを取得する\n(認証情報を残さない)"] --> B2["Issueのtitle/bodyを読み込む"]
        B2 --> B3["Claude Code で実装\n（git commit・push・ghコマンド禁止）"]
        B3 --> B5["別の Claude が変更を確かめる\n（読むだけ。最大2往復）"]
        B5 -->|"直した（1回まで）"| B5
        B5 --> B4["トークンが含まれていないか調べ、\n変更内容と要約を保存"]
    end

    B4 -->|ファイルだけを渡す| C1

    subgraph job2["ジョブ: publish\n(GitHub App の権限で書き込む)\n※Claudeは動かさない"]
        direction TB
        C1["変更内容と要約を受け取る"] --> C2{"変更はある?"}
        C2 -- なし --> C3["Issueにコメント"]
        C2 -- あり --> C4{".github/ の変更を\n含む?"}
        C4 -- いいえ --> C5["コミットしてpush\n→ PRを作成"]
        C3 --> C6{"確認が必要な点の\nファイルがある?"}
        C5 --> C6
        C6 -- はい --> C7["1ファイルごとにIssueを作成し、\nPR（なければ元のIssue）で知らせる"]
        C6 -- いいえ --> End1(["終了"])
        C7 --> End1
    end

    job2 --> Fin["ジョブ: finish\n(issues: write)\nラベルを「05_PR作成済み」か\n「02_確認待ち」にする。\n失敗したときはIssueに通知"]
    C4 -- はい --> Fin
    job1 -.失敗時.-> Fin
```

### 設計上のポイント（人間向け）

- **Claude Code には書き込みできるトークンを渡さない。** `claude-code-action` は受け取ったトークンを Claude の環境変数や git の設定に入れるため、Claude の Bash ツールから読めます。そこで、Claude を動かす `implement` ジョブのトークンは読み取り専用にし、書き込みに使う GitHub App の秘密鍵は、Claude が動かない `publish` ジョブだけに渡しています。`git push` や `gh` の禁止を `curl` などで迂回されても、リポジトリには書き込めません。
- **コミット・push・PR作成・Issueコメントは、すべて [scripts/](../scripts/README.md) のスクリプト（固定の処理）が行う。** `implement` から `publish` に渡すのは、変更内容と要約のファイルだけです。変更に `.github/` 配下が含まれていれば、push せずに失敗させます。
- **起動できる人を制限する。** `start` と `implement` ジョブの `if` で、ラベルを付けた人（手動のときは実行した人）が許可した人かを確かめます。Issue を書いた人は問いません。許可した人が、読んでからラベルを付けるためです。後から書き換えられても影響しないように、Claude にはラベルを付けた時点のタイトルと本文を渡します。手動の実行では、`implement` が動いた時点の内容を読みます。加えて `claude-code-action` も、書き込み権限があるかを確認します。
- **ラベルの付け間違いで始まらないようにする。** `start` が、その Issue から作った PR が開いていないかを確かめ、1分待ちます。その間にラベルを外せば始まりません。待つのは、動き始めると Claude の利用枠を使い、不要な PR ができるためです。
- **トークンは `main` のワークフローからしか読めない場所に置く。** Environment を `ai-implement` と `ai-publish` に分けています（[作り方](../../docs/notes/github-actions.md)）。
- **成果物にトークンが含まれていれば止める。** 保存する前に `implement` がトークンそのものを探し、`publish` がトークンの形をした文字列を探します。文字を分けて書くなど、形を変えられたものは見つけられません。
- **PR を出す前に、別の Claude が変更を確かめる。** 変更を作った Claude は自分の思い込みに気づきにくいため、経緯を知らない [goldfish-review](../../.claude/agents/goldfish-review.md) に、依頼と差分だけを渡して見せます。考え方は Google の [Elephant-Goldfish Model](https://github.com/google/elephant-goldfish-model) を参考にしました。最大2往復で、2回目は1回目の問題を直したときだけ行います。残った問題は PR に書きます。レビュー役は裏で動かさない設定（`CLAUDE_CODE_DISABLE_BACKGROUND_TASKS`）にしています。裏で動かすと、`claude-code-action` が結果を待たずに打ち切るためです。テストや人間の確認の代わりにはなりません。
- **使用量を記録する。** 実行画面の Summary に、やり取りの回数、レビューの回数、使用量を書きます。上限やモデルを見直すときに使います。
- **Claude の同時実行は1件まで。** `concurrency` で直列化し、Claude の利用枠を使い切らないようにしています。
- **フォローアップIssueの自動作成。** Claude は、判断できなかったこと・今回対応しなかったこと・範囲外で見つけたバグを、1件ずつ `.ai/followups/` のファイルに書きます。`publish` ジョブが、1ファイルから1つの Issue を作ります（最大5件）。形式は [followup-issue.md](../followup-issue.md) で決め、足りない見出しがあれば Issue に書き添えます。Issue には「02_確認待ち」が付きます。「03_Workflows実行依頼」を GitHub App が付けても、起動できる人ではないため実装は始まりません（人間が内容を見て判断します）。
- **状態のラベルは、Claude が動かないジョブで付け替える。** Claude を動かす `implement` は読み取り専用なので、前後の `start` と `finish` が行います。`finish` は、失敗や時間切れで止まっても動き、「04_Workflows実行中」のまま残さないようにします。標準のトークンで付け替えるので、付け替えをきっかけに別の実行は始まりません。
- **同じ Issue の処理は、1つずつ順番に動かす。** 同時に動くと、前の実行の `finish` が次の実行の状態を上書きしたり、「01_作成中」が後から付いたりするためです。`label-new-issue.yml` とも同じ `concurrency` のグループを使います。

## ai-review.yml

```mermaid
flowchart TD
    Start(["CI が成功\nor 手動実行(pr_number指定)"]) --> A{"ジョブ: select\n(読み取りのみ)\nレビューする PR?"}
    A -- いいえ --> Skip(["レビューしない"])
    A -- はい --> B["ジョブ: review\n(読み取りのみ)\nClaude が差分と関係するファイルを読む"]
    B -->|レビューの結果と差分だけを渡す| C["ジョブ: publish\n(kakehashi-reviewer の権限で書き込む)\n※Claudeは動かさない\n指摘を PR にコメントする"]
    C --> H(["人間が確かめて、承認・マージする"])
    B -.失敗時.-> F["ジョブ: notify-failure\nPR に知らせる"]
    C -.失敗時.-> F
```

自動でレビューするのは、次をすべて満たす PR です。

- `main` 向けで、このリポジトリのブランチから作られ、下書きではない（fork と Dependabot の PR は見ない）
- 最後に push したのが、リポジトリの持ち主か `kakehashi-ai[bot]`
- AI レビューが2回未満で、今の版をまだ見ていない
- 自動実装が作ったばかりではない（PR を作る前に確かめているため。その後に push があれば見る）

もう一度見てほしいときは、Actions の「AI review」の「Run workflow」に PR の番号を入力します。回数の上限と、下書きかどうかは問いません。

### 設計上のポイント（人間向け）

- **PR の中の文章に従ってしまっても、何も書き換えられないようにする。** 差分には、Claude への偽の指示が書かれているおそれがあります。Claude に渡すのは、読み取り専用のトークンと、ファイルを読む道具だけです。書き込みは、Claude が動かない `publish` ジョブが、決まった形に直して行います。
- **PR の版は `pr/` に分けて置く。** リポジトリの一番上には `main` を置き、Claude の設定と hook は `main` のものを使います。PR の中で変えられた hook が動くのを防ぐためです。PR の中のスクリプトも実行しません。
- **承認はしない。** スクリプトは「コメント」だけを送ります。承認とマージは人間が行います。
- **CI が成功してから始める。** 機械で見つかる問題を先に直し、Claude の利用枠を節約するためです。
- **2回目は、前の指摘が直ったかと、新しい差分だけを見る。** 同じ指摘の繰り返しを防ぐためです。
- **失敗したら PR に知らせる。** レビューされていないことに気づかないまま、マージするのを防ぐためです。レビューの成功は、マージの条件にはしていません。

## ci.yml

すべての PR で、次の4つを調べます。途中で失敗しても残りを続けるので、1回で問題がすべて分かります。

| 検査 | 使うもの |
| --- | --- |
| ワークフローの書き方 | [actionlint](https://github.com/rhysd/actionlint)。対応していない書き方は [actionlint.yaml](../actionlint.yaml) で対象から外す |
| シェルスクリプトの書き方 | [shellcheck](https://www.shellcheck.net/) |
| スクリプトの試験 | [scripts/](../scripts/README.md) の `test-*.sh` |
| 文書のリンク切れと、`docs/` の目次への載せ忘れ | [check-docs.sh](../scripts/ci/check-docs.sh) |

PR の中のファイルを実行するので、シークレットと書き込みの権限は渡しません。Kotlin のビルドとテストは、雛形ができたら別のジョブとして加えます。

## toolchain-check.yml

```mermaid
flowchart LR
    PR["mise.toml / .devcontainer/**\nを変更するPR"] --> J1["actions-toolchainジョブ\nsetup-toolchain action が動くか確認"]
    PR --> J2["devcontainer-buildジョブ\nDockerfileから実際にビルドし\njava -versionを確認"]
```

開発環境の定義（JDKバージョンやdevcontainer）を変えたときに、手元の環境が壊れた状態で `main` に入るのを防ぐゲート役です。
