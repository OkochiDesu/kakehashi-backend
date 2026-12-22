# .github/workflows/

GitHub Actions のワークフロー本体。15あります。

| ワークフロー | トリガー | 役割 |
| --- | --- | --- |
| [ai-implement.yml](ai-implement.yml) | Issueに「Issue_Workflows実行依頼」ラベルを付ける / 手動実行 | Issueの内容をClaude Codeが実装し、PRを作る |
| [ai-review.yml](ai-review.yml) | CIの成功 / 手動実行 | PRをClaudeがレビューし、指摘をコメントする |
| [review-submitted.yml](review-submitted.yml) | PRのレビューの送信 | 次の `ai-fix.yml` を始めるきっかけを作る |
| [ai-fix.yml](ai-fix.yml) | `review-submitted.yml` の成功 / PR の会話欄へのコメント / CI の終了 / 手動実行 | PRの指摘と CI の失敗をClaudeが直し、返信する |
| [pr-conflict-scan.yml](pr-conflict-scan.yml) | `main` への push / PR の CI の開始 / 手動実行 | `main` と競合した PR を探し、AI が作った PR では次の `ai-resolve-conflict.yml` に解消を頼み、ほかの PR ではラベルで知らせる |
| [ai-resolve-conflict.yml](ai-resolve-conflict.yml) | `pr-conflict-scan.yml` が送るイベント（`repository_dispatch`） | 頼まれた PR の競合を Claude が解消する |
| [label-new-issue.yml](label-new-issue.yml) | Issue作成 | 人間が登録したIssueを、最初の状態「Issue_作成中」にする |
| [ci.yml](ci.yml) | すべてのPR（作成、push、下書きの解除） / 手動実行 | スクリプト、ワークフロー、文書を検査する |
| [toolchain-check.yml](toolchain-check.yml) | `mise.toml`/`.devcontainer/**` を変更するPR | 開発環境の定義が壊れていないか確認する |
| [human-tasks.yml](human-tasks.yml) | すべてのPR（本文の編集を含む） | PRの本文の「マージ前に人間がすること」が終わるまで失敗する |
| [report-failures.yml](report-failures.yml) | 毎日9時（日本時間） / 手動実行 | `main` で失敗したワークフローがあれば、Issueを作る |
| [codeql-issues.yml](codeql-issues.yml) | 毎日9時30分（日本時間） / 手動実行 | CodeQL のアラートごとに Issue を作り、アラートが閉じたら Issue も閉じる |
| [pr-ready.yml](pr-ready.yml) | CI、AI レビュー、自動修正、競合の確認と解消、レビューの送信の開始と終了（PR の作成と push では CI が始まる） / PR の会話欄へのコメント / 手動実行 | 人間がレビューしてよい PR に「PR_確認待ち」ラベルを付ける |
| [sync-labels.yml](sync-labels.yml) | `.github/labels.yml` を変える PR と、その `main` への push / 手動実行 | GitHub のラベルを、`.github/labels.yml` の一覧に合わせる |
| [project-map.yml](project-map.yml) | `main` への push / 手動実行 | 構成の地図（[docs/map](../../docs/map/README.md)）を作り直し、GitHub Pages に公開する |

## ai-implement.yml

```mermaid
flowchart TD
    Start(["「Issue_Workflows実行依頼」ラベルが付く\nor 手動実行(issue_number指定)"]) --> B0{"起動できる人?"}
    B0 -- はい --> A0{"ジョブ: start\n(issues: write)\n開いている PR がなく、\n1分以内にラベルが\n外されていない?"}
    A0 -- いいえ --> Skip
    A0 -- はい --> A1["ラベルを「Issue_Workflows実行中」にする"]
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

    job2 --> Fin["ジョブ: finish\n(issues: write)\nラベルを「Issue_PR作成済み」か\n「Issue_確認待ち」にする。\n失敗したときはIssueに通知"]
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
- **Claude の同時実行は、リポジトリの変数 `CLAUDE_MAX_PARALLEL` の件数まで（未設定なら1件）。** Claude の利用枠を使い切らないためです。`concurrency` には「同時に N 件まで」という指定がないので、Issue か PR の番号を N で割った余りで列に分け、同じ列は1件ずつ動かします。列は `ai-fix.yml` と `ai-resolve-conflict.yml` と共通です（[決め方](../scripts/claude-concurrency/choose-concurrency-group.sh)、[設定の仕方](../../docs/notes/github-actions.md)）。
- **フォローアップIssueの自動作成。** Claude は、判断できなかったこと・今回対応しなかったこと・範囲外で見つけたバグを、1件ずつ `.ai/followups/` のファイルに書きます。`publish` ジョブが、1ファイルから1つの Issue を作ります（最大5件）。形式は [followup-issue.md](../followup-issue.md) で決め、足りない見出しがあれば Issue に書き添えます。Issue には「Issue_確認待ち」が付きます。「Issue_Workflows実行依頼」を GitHub App が付けても、起動できる人ではないため実装は始まりません（人間が内容を見て判断します）。
- **状態のラベルは、Claude が動かないジョブで付け替える。** Claude を動かす `implement` は読み取り専用なので、前後の `start` と `finish` が行います。`finish` は、失敗や時間切れで止まっても動き、「Issue_Workflows実行中」のまま残さないようにします。標準のトークンで付け替えるので、付け替えをきっかけに別の実行は始まりません。
- **同じ Issue の処理は、1つずつ順番に動かす。** 同時に動くと、前の実行の `finish` が次の実行の状態を上書きしたり、「Issue_作成中」が後から付いたりするためです。`label-new-issue.yml` とも同じ `concurrency` のグループを使います。

## ai-review.yml

```mermaid
flowchart TD
    Start(["CI が成功\nor 手動実行(pr_number指定)"]) --> A{"ジョブ: select\n(読み取りのみ)\nレビューする PR?"}
    A -- いいえ --> Skip(["レビューしない"])
    A -- "自動実装が\n作ったばかり" --> N["ジョブ: notify-skipped\n(PR への書き込み)\nレビューしない理由を PR のコメントに書く。\n前のコメントがあれば書き直す"]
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
- 自動実装が作ったばかりではない（PR を作る前に確かめているため。その後に push があれば見る）。このときだけ、レビューしない理由を PR のコメントに書く（`notify-skipped` ジョブ）。同じ PR では、前のコメントを書き直す

もう一度見てほしいときは、Actions の「PR - AI review」の「Run workflow」に PR の番号を入力します。回数の上限と、下書きかどうかは問いません。手動の実行は、自動のレビューの回数に数えません。レビューの見出しには、自動と手動を合わせた通しの番号を書き、手動の実行には「手動の実行」と付けます（例: 「AI レビュー（3回目、手動の実行）」）。前の指摘が直ったかに加えて、PR 全体を初めから見直します。

重大度は、その問題が残ったときに何が起きるかで決まります。Claude は「影響の種類」を選ぶだけで、重大度はスクリプトが次の表から決めます。複数に当てはまるときは、表の上にあるものを選びます。

| 重大度 | 影響の種類 | 何が起きるか |
| --- | --- | --- |
| High（高） | 情報漏えい・不正な操作 | トークンや個人情報が見える。権限のない人や、悪意のある入力が、実行や書き込みをできる |
| High（高） | 確認のすり抜け | 人間の承認、CI、秘密情報の検査などが、行われないまま通る。検査に失敗しても「問題なし」として進む |
| High（高） | データの消失 | データ、コード、ほかの人の変更が消えるか、上書きされ、元に戻せない |
| High（高） | 主な機能の停止 | 特別な条件がなくても、PR の目的の機能か、今まで動いていた機能が、動かないか誤った結果を返す |
| Medium（中） | 条件付きの誤動作 | 失敗したとき、同時に動いたとき、やり直したとき、特殊な入力のときだけ、動かないか誤った結果を返す |
| Medium（中） | 誤った案内 | 表示や文書のとおりに操作すると、失敗するか、違う結果になる |
| Medium（中） | 依頼とのずれ | 依頼の「完了の条件」を満たしていない。頼まれていない変更が、説明なしに入っている |
| Medium（中） | 試験の不足 | 新しい動作か、失敗する場合の試験がなく、壊れても CI で気づけない |
| Low（低） | 文書の誤り | 説明が実際と違うが、そのとおりに操作しても失敗しない |
| Low（低） | ルール違反 | `docs/rules/` か `CLAUDE.md` のルールに反しているが、動作は変わらない |

どれにも当てはまらない問題と、好みの違いは報告しません。GitHub Copilot は重大度の基準を公開していないため、このリポジトリの PR に Copilot が付けた重大度（#6、#13、#19、#23、#24 の24件）の傾向をもとに決めました。種類を変えるときは、`ai-review.yml` の指示と `--json-schema`、`post-review.sh`、この表を一緒に直します。

### 設計上のポイント（人間向け）

- **PR の中の文章に従ってしまっても、何も書き換えられないようにする。** 差分には、Claude への偽の指示が書かれているおそれがあります。Claude に渡すのは、読み取り専用のトークンと、ファイルを読む道具だけです。書き込みは、Claude が動かない `publish` ジョブが、決まった形に直して行います。
- **PR の版は `pr/` に分けて置く。** リポジトリの一番上には `main` を置き、Claude の設定と hook は `main` のものを使います。PR の中で変えられた hook が動くのを防ぐためです。PR の中のスクリプトも実行しません。
- **承認はしない。** スクリプトは「コメント」だけを送ります。承認とマージは人間が行います。
- **CI が成功してから始める。** 機械で見つかる問題を先に直し、Claude の利用枠を節約するためです。
- **指摘は、決まった項目に分けて書く。** 重大度は High（高）、Medium（中）、Low（低）の3つで、高い順に並べます。「問題」「起きる場面」「直し方」は人間が読む部分です。折りたたんだ「変える場所」と「完了の条件」は、`ai-fix.yml` の Claude が作業の範囲と終わりの基準に使い、直し方がぶれるのを防ぎます。
- **変更の内容で、モデルを分ける。** 文書（`docs/` の `.md` と `README.md`）だけの PR は `sonnet`、コードや設定を含む PR は `opus` で見ます。`docs/rules/` と `.claude/` の文書は、Claude が従うルールや指示で、誤りがその後の作業すべてに影響するため、`opus` で見ます。手元の試験では、難しい問題を見つける力が、`sonnet` は実行するたびに大きく変わり、`opus` は安定していたためです。どちらも見落としはあります。必要な項目がそろっているかなど、機械で調べられるものは CI で見つけます。
- **2回目は、前の指摘が直ったかと、新しい差分だけを見る。** 同じ指摘の繰り返しを防ぐためです。1回目に見落とした問題は、自動の2回目では見つかりません。
- **持ち主が PR で頼んだことも、依頼として渡す。** 会話欄、レビューの本文、行へのコメントに持ち主が書いた頼みを、PR の説明と Issue と一緒に渡します。渡さないと、その頼みで入れた変更を「頼まれていない変更」と指摘し、自動修正が頼みを取り消してしまうためです（[infra-0017](../../docs/adr/infra-0017-owner-requests-priority.md)）。
- **失敗したら PR に知らせる。** レビューされていないことに気づかないまま、マージするのを防ぐためです。レビューの成功は、マージの条件にはしていません。

## ai-fix.yml

```mermaid
flowchart TD
    R(["人間か kakehashi-reviewer が\nPR のレビューを送信"]) --> N["review-submitted.yml\n(権限なし。知らせるだけ)"]
    N --> S{"ジョブ: select\n(読み取りのみ)\n返信していない指摘がある?"}
    C(["持ち主が PR の\n会話欄にコメント"]) --> S
    M(["手動実行(pr_number指定)"]) --> S
    CIF(["PR の CI（ci.yml）が失敗"]) --> S
    S -- いいえ --> Skip(["何もしない"])
    S -- "対応しない PR に\n指摘がある" --> U["ジョブ: notify-unsupported\n(PR への書き込み)\n理由を PR のコメントに書く。\n前のコメントがあれば書き直す"]
    S -- はい --> F["ジョブ: fix\n(読み取りのみ)\nClaude が指摘を確かめて直し、\n別の Claude が1回確かめる"]
    F -->|変更内容と返信のファイルだけを渡す| P["ジョブ: publish\n(kakehashi-ai の権限で書き込む)\n※Claudeは動かさない\nPR のブランチに push し、1件ずつ返信する"]
    P --> CI(["CI → ai-review.yml"])
    F -.失敗時.-> E["ジョブ: notify-failure\nPR に知らせる"]
    P -.失敗時.-> E
```

| 項目 | 内容 |
| --- | --- |
| 対応する PR | `kakehashi-ai[bot]` が作り、`main` 向けで、設定（`.github/`、`.claude/`、`.githooks/`、`.devcontainer/`、`CLAUDE.md`、`mise.toml`）を変えないもの |
| 対応する指摘 | リポジトリの持ち主と `kakehashi-reviewer[bot]` が、PR の行かレビューの本文に書いたもの。持ち主が PR の会話欄に書いたコメント（質問や連絡も含む）。返信済みと解決済みのものは除く |
| 対応しない指摘 | ほかの人やほかの bot が書いたもの、承認と一緒に書いたもの、人間のアカウントで投稿した Claude の返信（「Claude Code からの返信です。」で始まるもの） |
| 返信の種類 | 対応した、対応しない（理由を書く）、確認したい（選択肢を書く）、ファイルを変えずに答えた・返事をした |
| CI の失敗 | 対応する PR の CI が失敗したら、失敗したステップとログを1件の指摘として直す。直すのは、コードを直せば治るステップ（「Gradle でビルドとテストを行う」と「文書のリンク切れと、目次への載せ忘れを調べる」）が失敗したときだけで、1つの PR で2回まで |

CI の失敗を直さないとき（ほかのステップの失敗、時間切れ、ジョブが始まらなかった、2回直しても失敗した）は、理由を PR のコメントに書き、ラベル「PR_AI対応不可」を付けます（`notify-ci` ジョブ）。Claude がファイルを変えずに終えたときと、自動の修正そのものが失敗したときも、同じラベルを付けます。CI の失敗の修正をやり直すときは、`ai-fix.yml` の実行ログの「Re-run all jobs」を押します。「Run workflow」では、CI の失敗ではなく指摘を集めるので、CI の失敗は直りません。CI が成功すると、ラベルは外れます（`clear-ci-label` ジョブ）。設定を変える PR と、人間が作った PR では、CI の失敗について何も書きません。CI の結果は PR の画面に出るので、手元で直します。

`ai-fix.yml` は、対応しない PR のレビューや会話欄のコメントでも始まり、`select` ジョブで直さないと決めます。対応しない PR に、返信していない指摘があるときは、その理由と次にすることを、PR の会話欄に `github-actions[bot]` が書きます。コメントは1つの PR に1つだけで、指摘が付くたびに書き直します。

「確認させてください」と返信が来たら、その指摘に答えを返信すると、もう一度始まります。始まらないとき（PR が `main` と競合しているときなど）は、Actions の「PR - AI fix」の「Run workflow」に PR の番号を入力します。

### 設計上のポイント（人間向け）

- **きっかけを2つのワークフローに分ける。** レビューの送信で動くワークフローは、`main` ではなく PR の版で動くため、`main` からしか使えないシークレットを読めません。`review-submitted.yml` は何もせずに終わり、その完了をきっかけに、`main` の版の `ai-fix.yml` が動きます。`review-submitted.yml` は PR の中で書き換えられるので、`ai-fix.yml` は、PR と指摘を書いた人を GitHub に問い合わせて確かめ直します。
- **信用する人の文章だけを Claude に渡す。** 公開のリポジトリでは、知らない人も PR にコメントできます。同じ会話の中でも、知らない人の返信は取り除きます。
- **Claude には書き込みをさせない。** `ai-implement.yml` と同じ守り方です。返信の宛先は、Claude が動いたジョブを通さずに渡すので、Claude が別の場所に書き込ませることはできません。設定の変更が含まれていれば、push せずに止めます。
- **対応しない理由のコメントは、書き直して1つにする。** 指摘のたびに新しく書くと、同じコメントが並ぶためです。前のコメントを画面に出ない目印で探して書き直す、広く使われているやり方（[sticky-pull-request-comment](https://github.com/marocchino/sticky-pull-request-comment)）を使います。GitHub Actions のトークンで書いたコメントは、ほかのワークフローを動かさないので、繰り返しになりません。
- **会話欄のコメントは、持ち主のものだけで始める。** `kakehashi-ai` の返信も会話欄のコメントなので、書いた人で絞らないと、返信に返信し続けます。コメントへの返信には、どのコメントへの返信かを示す HTML コメントを付け、返信済みかを調べるのに使います。返事のいらない連絡（お礼など）でも Claude が動き、1文で返事をします。
- **AI 同士で直し続けない。** 自動のレビューは1つの PR で2回までなので、AI の指摘への自動の対応も2回で終わります。`kakehashi-ai` の返信では始まりません。人間の指摘には、上限がありません。
- **持ち主の頼みを、AI レビューの指摘で取り消さない。** 前に対応したものも含めて、持ち主の頼みを Claude に渡します。AI レビューの指摘が、その頼みで入れた変更を取り消すか変えるものなら、直さずに question で返し、持ち主に決めてもらいます（[infra-0017](../../docs/adr/infra-0017-owner-requests-priority.md)）。
- **人間が書き込んだ指摘は、人間が解決する。** 直ったかを確かめてもらうためです。AI の指摘に人間が返信したときも同じです。AI だけの指摘は、直したときだけ自動で解決済みにします。直している間にコメントが増えていれば、解決済みにしません。直さなかったものは、人間が判断できるように残します。
- **指摘への対応は、全体で1つずつ順番に動かす。** 同時に動くと、同じ指摘に二重に対応するためです。PR ごとに分けないのは、自動の実行では PR の番号が分からないことがあり、手動の実行と重なるのを防げないためです。`CLAUDE_MAX_PARALLEL` を2以上にしても、自動修正どうしは同時に動きません。
- **直している間に新しい push があれば、上書きせずに止める。** 手元の作業と重なっても、どちらの変更も失わないためです。
- **許可されなかった操作を記録する。** 実行画面の Summary に、使用量と一緒に、Claude が許可されずに行えなかった操作の件数と、ツールの名前と対象のファイルを書きます。指摘を直せなかった原因を調べるためです。公開のリポジトリで誰でも見られるので、コマンドの中身と書き込む内容は書かず、コマンドは名前だけを書きます。パスとコマンドの名前にトークン（そのもの、base64 に変えたもの、トークンの形をした文字列）が含まれていれば、表を書きません。
- **claude-code-action の PR の信用の確認（`restrict_untrusted_prs`）は止める。** PR の作成者の `kakehashi-ai[bot]` は App なので、action は書き込みの権限を確かめられず、`./gradlew` の実行とファイルの書き換えを拒否するためです。信用してよい PR かは `select` が確かめます（[infra-0014](../../docs/adr/infra-0014-claude-trust-ai-prs.md)）。
- **Claude は auto mode で動かす。** `allowed_bots` を指定すると、action は auto mode を使わず、許可の一覧にある操作しか通しません。`.claude/settings.json` の許可があっても、ファイルの書き換えと `ls` が拒否されたので、`--permission-mode auto` を指定し、自動実装と同じ動き方にします（[infra-0016](../../docs/adr/infra-0016-claude-permission-mode-auto.md)）。

## pr-conflict-scan.yml と ai-resolve-conflict.yml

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

PR が `main` と競合すると、マージできなくなります（[ADR infra-0011](../../docs/adr/infra-0011-ai-resolve-conflict.md)）。競合を探す `pr-conflict-scan.yml` と、Claude が解消する `ai-resolve-conflict.yml` は、イベント（`repository_dispatch`）だけでつながります（[ADR infra-0015](../../docs/adr/infra-0015-resolve-conflict-dispatch.md)）。

| PR | すること |
| --- | --- |
| `kakehashi-ai[bot]` が作り、設定（`.github/`、`.claude/`、`.githooks/`、`.devcontainer/`、`CLAUDE.md`、`mise.toml`）を変えず、今の版をリポジトリの持ち主か `kakehashi-ai[bot]` が push した PR | Claude が `main` を取り込んで競合を解消し、`main` を取り込むコミット（merge のコミット）を push する。解消した内容を PR のコメントに書く |
| 人間が作った PR、設定を変える PR、今の版をほかの人が push した PR | ラベル「PR_競合あり」を付け、AI が解消しない理由をコメントに書く |
| Dependabot の PR | 何もしない。Dependabot が自分で rebase する |

AI が解消できなかったとき（Claude が解消できないと答えた、競合の印が残っていた、設定のファイルを書き換えていた、push が拒否された、途中で止まった）も、ラベル「PR_競合あり」を付け、理由をコメントに書きます。そのラベルが付いている間は、`main` が進んでも自動ではやり直しません。やり直すときは、Actions の「PR - Conflict scan」の「Run workflow」に PR の番号を入力します。競合がなくなると、ラベルは外れます。

### 設計上のポイント（人間向け）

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
- **Claude は auto mode で動かす。** `ai-fix.yml` と同じ理由です（[infra-0016](../../docs/adr/infra-0016-claude-permission-mode-auto.md)）。
- **解消している間に新しい push があれば、上書きせずに止める。** 新しい版の CI が始まると、もう一度調べます。

## ci.yml

すべての PR で、次の5つを調べます。途中で失敗しても残りを続けるので、1回で問題がすべて分かります。

| 検査 | 使うもの |
| --- | --- |
| ワークフローの書き方 | [actionlint](https://github.com/rhysd/actionlint)。対応していない書き方は [actionlint.yaml](../actionlint.yaml) で対象から外す |
| シェルスクリプトの書き方 | [shellcheck](https://www.shellcheck.net/) |
| スクリプトの試験 | [scripts/](../scripts/README.md) の各フォルダと `.claude/hooks/` の `tests/test-*.sh` |
| 文書のリンク切れと、`docs/` の目次への載せ忘れ | [check-docs.sh](../scripts/ci/check-docs.sh) |
| アプリのビルドとテスト | `./gradlew build`。JDK は `mise.toml` の版（[setup-toolchain](../actions/setup-toolchain/README.md)）。`gradlew` がないうちは飛ばす |

PR の中のファイルを実行するので、シークレットと書き込みの権限は渡しません。自動実装と自動修正の Claude も、同じ JDK で `./gradlew build` を実行し、成功を確かめてから終えます。

## human-tasks.yml

PR の本文の「## マージ前に人間がすること」に、チェックの付いていない項目（`- [ ]`）があれば失敗します。このジョブの成功をマージの条件にしているので、作業が終わるまでマージできません。PR の本文を編集したときにも動くので、チェックを付けるとすぐに通ります。

- **ci.yml とは分ける。** ci.yml が失敗すると AI レビューが始まらないため、人間の作業が残っている間もレビューを受けられるようにします。また、ci.yml が本文の編集で動くと、成功のたびに AI レビューが動き直し、実行中のレビューが止まります。
- **PR の版のスクリプトで動く。** PR の中で検査を書き換えると、作業が残っていても通せます。設定を変える PR は人間が確かめてからマージするので、この点も確認の対象にします。

## report-failures.yml

毎日9時（日本時間）に、直近26時間に `main` で終わったワークフローの失敗（`failure`、`startup_failure`、`timed_out`）を調べます。失敗があれば、ワークフローごとに「Actions の失敗: <ワークフローの名前>」という Issue を作り、リポジトリの持ち主を担当者にします。

- **毎日調べる形にする。** `main` で動くワークフローは、失敗しても PR に知らせが出ないことがあります。ジョブが1つも動かずに止まる `startup_failure` は、ほかのワークフローのきっかけになるかを確かめていないので、失敗を待たずに毎日調べます。
- **失敗の後に成功していれば、Issue を作らない。** 人間がすでに直した失敗で、Issue を増やさないためです。直ったかどうかは、AI に推測させず、同じワークフローが後で成功したかで決めます。途中が skipped（条件に合わず動かなかった）だけのときは、直った証拠にしません。
- **終わった時刻で選び、26時間を調べる。** 作られた時刻で選ぶと、毎日の実行のときにまだ動いていた実行が、どの日にも数えられないためです。24時間より長くするのは、毎日の実行が遅れても、前の日に調べた範囲と重なるようにするためです。
- **同じワークフローの失敗は、Issue を閉じるまで1つにまとめる。** 毎日同じ Issue が増えると、読まれなくなるためです。直したら Issue を閉じます。
- **Claude は動かさない。** Claude の利用枠は使いません。作る Issue には、「Issue_Workflows実行依頼」ラベルを付けないよう書きます。自動実装は、このラベルでしか始まりません。

## codeql-issues.yml

```mermaid
flowchart TD
    T["毎日9時30分 / 手動実行"] --> A["CodeQL のアラートをすべて読む"]
    A --> B{"開いているアラートの\nIssue の状態"}
    B -- ない --> C["Issue を作り、「Issue_確認待ち」を付ける"]
    B -- 「完了」で閉じてから1日以上 --> R["直っていないとコメントし、開き直して「Issue_確認待ち」にする"]
    B -- 開いている、または「対応しない」で閉じた --> N["何もしない"]
    A --> D{"開いている Issue の\nアラートが閉じたか"}
    D -- 直った --> E["理由をコメントし、完了として閉じる"]
    D -- 人間が閉じた --> F["閉じた理由をコメントし、対応しないとして閉じる"]
    C --> H["持ち主が中身を確かめ、「Issue_Workflows実行依頼」を付ける"]
    H --> I["ai-implement.yml が PR を作る"]
```

CodeQL のアラートごとに Issue を作ります。本文は Issue のフォーム（`ai-task.yml`）の見出しに合わせるので、持ち主がラベルを付ければ、そのまま自動実装が直します。決めたことと理由は [infra-0018](../../docs/adr/infra-0018-codeql-alert-issues.md) にあります。

- **毎日調べる形にする。** アラートができたときのイベント（`code_scanning_alert`）は、GitHub Actions のきっかけにできないためです。アラートができてから Issue になるまで、最大で1日かかります。
- **重大度にかかわらず、すべてのアラートを Issue にする。** 直さないアラートは、人間が Security タブで閉じれば、次の実行で Issue も閉じます。
- **同じアラートの Issue は1つだけ作る。** GitHub Actions が作った Issue を、本文の最後の目印（`<!-- codeql-alert:番号 -->`）で見分けます。作成者も確かめるのは、公開のリポジトリでは誰でも目印入りの Issue を作れ、それで知らせを止められるためです。
- **「完了」で閉じた Issue は、アラートが開いたままなら開き直す。** 自動実装で直したつもりでも、直っていないことがあるためです。閉じてから1日待つのは、PR のマージで Issue が閉じた直後は、`main` の CodeQL がまだ動き終えていないことがあるためです。「対応しない」で閉じた Issue は、人間の判断を残すため開き直しません。
- **`.github/` のアラートは、手元で直すよう書く。** 自動実装は `.github/` を変えられないためです。
- **Claude は動かさない。** 自動実装を始めるかは、持ち主がラベルで決めます。

## pr-ready.yml

人間がレビューしてよい PR に、ラベル「PR_確認待ち」を付けます。PR の一覧をこのラベルで絞ると（リンクは [README](../../README.md) の「人間が行うこと」）、今レビューしてよい PR だけが出ます。次をすべて満たす PR に付け、満たさなくなったら外します。

- 下書きではない
- `main` と競合していない。GitHub が競合を計算し終えていないときは、競合していないとみなす
- 今の版で、CI（`ci.yml` のジョブ「check」）が成功している
- 今の版の AI レビューが終わっている。今の版をレビュー済みか、自動のレビューが上限（2回）に達したか、自動実装が作ったばかりの PR。Dependabot の PR は、AI レビューが動かないので待たない
- AI レビューの指摘に、すべて返信が付いている。行への指摘は解決済みか、最後に Claude の返信があるもの。レビューの本文の指摘は、返信済みを示す HTML コメントがあるもの。Claude の返信は、`kakehashi-ai` の投稿か、持ち主のアカウントで「Claude Code からの返信です。」から始まる投稿

push すると、新しい版の CI がまだないので外れます。CI、AI レビュー、指摘への対応が終わると、また付きます。条件を満たす PR が複数あれば、すべてに付きます。GitHub から読み取れなかった PR のラベルは変えず、実行を失敗にします。

- **毎回、開いている PR をすべて調べ直す。** AI レビューや自動修正は `workflow_run` で動くので、その終了をきっかけにしても、どの PR のことかが分かりません。PR は数件なので、すべてを調べても短く終わり、取りこぼしもありません。
- **下書きを解除したら、CI からやり直す。** 下書きの間は AI レビューが飛ばされるためです。`ci.yml` は下書きの解除でも動き、その成功をきっかけに AI レビューが動きます。
- **CI などの開始と終了（`workflow_run`）で動かし、PR のファイルは取り出さない。** `workflow_run` は `main` の版で動くので、PR の版のワークフローに書き込みをさせずに済みます。PR の作成、push、下書きの解除では CI が始まるので、その開始で、新しい版のラベルをすぐに外せます。`pull_request_target` は使いません。公開リポジトリでは、GitHub が既定でブロックするためです。下書きに戻しただけでは CI が動かないので、次のきっかけ（コメントなど）までラベルが残ります。
- **`main` への push では、競合の確認が終わってから調べる。** `main` が進むと PR が競合することがありますが、`main` への push の直後は、GitHub が競合を計算し終えていません。`pr-conflict-scan.yml` は計算し終えるのを待つので、その終了をきっかけにします。
- **人間の指摘は数えない。** 人間が書いた指摘は、人間がレビューの中で確かめるためです。
- **AI レビューが動かない版には付かない。** AI レビューは、持ち主か `kakehashi-ai` が動かした CI の後にだけ動きます（`ai-review.yml`）。ほかの人が push した版には、持ち主が CI をやり直すか push するまで付きません。今は持ち主だけが push する運用なので、この制約を残します。
- **PR ではない Issue へのコメントでは、動いている実行を止めない。** 調べる PR がないので、すぐに終わる実行が、ほかのきっかけで動いていた判定を止めないようにします。
- **Claude は動かさない。** Claude の利用枠は使いません。

## sync-labels.yml

GitHub のラベルを、[.github/labels.yml](../labels.yml) の一覧に合わせます（[ADR infra-0010](../../docs/adr/infra-0010-labels-as-code.md)）。ラベルの名前はワークフローとスクリプトが使うので、ラベルもコードと同じ PR で変え、マージした時点でそろうようにします。

| きっかけ | 動くジョブ | すること |
| --- | --- | --- |
| `.github/labels.yml` かこのワークフローを変える PR | `dry-run` | 作る、直す、名前を変える、消すラベルを、実行ログに出す。ラベルは変えない |
| その `main` への push、`main` での手動の実行 | `sync` | 一覧のとおりに、ラベルを作る、直す、名前を変える。一覧にないラベルは消す |

- **一覧にないラベルは消す。** 一覧が GitHub のラベルのすべてを表すようにするためです。GitHub の画面で作ったラベルも消えるので、ラベルは一覧に足します。Dependabot が付けるラベル（dependencies、github_actions）も、一覧に書いています。
- **名前を変えるときは、前の名前を `from_name` に書く。** 作り直さずに名前を変えるので、付いている Issue と PR からラベルが外れません。名前を変えた後、次の PR で `from_name` を消します。
- **コードの中の名前は、CI で一覧と比べる。** [test-sync-labels.sh](../scripts/sync-labels/tests/test-sync-labels.sh) が、ワークフロー、スクリプト、文書の中のラベルの名前がすべて一覧にあるかと、Issue の状態の並びが `set-status.sh` と同じかを調べます。
- **Action は [crazy-max/ghaction-github-labeler](https://github.com/crazy-max/ghaction-github-labeler) を使う。** 一覧は、Action が GitHub の API で読むので、リポジトリは取得しません。

## project-map.yml

```mermaid
flowchart LR
    M["main への push"] --> B["build ジョブ\nファイルの中身から地図を作る\n（権限は読み取りだけ）"]
    B -->|地図の HTML だけ| D["deploy ジョブ\nGitHub Pages に公開する"]
```

構成の地図を、マージのたびに作り直して公開します。決めた理由は [infra-0019](../../docs/adr/infra-0019-project-map-pages.md) にあります。

- **PR では公開しない。** PR では `test-project-map.sh` が地図を作れるかだけを確かめます。
- **ジョブを分ける。** Pages に書き込む権限を、リポジトリのスクリプトを動かすジョブに渡さないためです。
- **`main` の保護の設定を読めなくても、止めない。** 必須の検査の表示だけを省き、ほかは公開します。

## toolchain-check.yml

```mermaid
flowchart LR
    PR["mise.toml / .devcontainer/**\nを変更するPR"] --> J1["actions-toolchainジョブ\nsetup-toolchain action が動くか確認"]
    PR --> J2["devcontainer-buildジョブ\nDockerfileから実際にビルドし\njava -versionを確認"]
```

開発環境の定義（JDKバージョンやdevcontainer）を変えたときに、手元の環境が壊れた状態で `main` に入るのを防ぐゲート役です。
