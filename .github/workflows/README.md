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

次のワークフローの流れと設計の理由は、長いので [docs/workflows/](../../docs/workflows/README.md) に分けています。

- [自動実装（ai-implement.yml）](../../docs/workflows/ai-implement.md)
- [AI レビュー（ai-review.yml）](../../docs/workflows/ai-review.md)
- [自動修正（ai-fix.yml、review-submitted.yml）](../../docs/workflows/ai-fix.md)
- [競合の解消（pr-conflict-scan.yml、ai-resolve-conflict.yml）](../../docs/workflows/conflict.md)

## 起動できる人

### ai-implement.yml

起動できるのは、リポジトリの持ち主だけです。ワークフローの `if` で、「Issue_Workflows実行依頼」ラベルを付けた人（手動のときは実行した人）を確かめています。

- ほかの人がラベルを付けても動きません。ほかの人や AI が作った Issue も、持ち主がラベルを付けると動きます。付ける前に、Issue の本文に Claude への不審な指示がないか確かめてください。
- Issue を作れる人も、リポジトリの設定で招待した人だけに制限しています（[設定の場所](../../docs/notes/repository-access.md)）。

### ai-review.yml

CI が成功すると自動で動きます。対象は、リポジトリの持ち主か `kakehashi-ai[bot]` が push した PR だけです。手動で起動できるのは、リポジトリの持ち主だけです。

### ai-fix.yml

リポジトリの持ち主か `kakehashi-reviewer[bot]` が、PR にレビューを書くと動きます。ほかの人が書いても動かず、その文章は Claude に渡りません。手動で起動できるのは、リポジトリの持ち主だけです。

### pr-conflict-scan.yml と ai-resolve-conflict.yml

`pr-conflict-scan.yml` は、`main` への push と、このリポジトリのブランチから作った PR の CI の開始で、自動で動きます。Claude が競合を解消するのは、`kakehashi-ai[bot]` が作り、設定を変えず、今の版の CI をリポジトリの持ち主か `kakehashi-ai[bot]` が始めた PR だけです。ほかの PR には、ラベルとコメントで知らせるだけで、Claude は動きません。手動で起動できるのは、リポジトリの持ち主だけです。

`ai-resolve-conflict.yml` は、`pr-conflict-scan.yml` が送るイベントでだけ動きます。ほかの人や App が送ったイベントでは動きません。

## ci.yml

すべての PR で、次の5つを調べます。途中で失敗しても残りを続けるので、1回で問題がすべて分かります。

| 検査 | 使うもの |
| --- | --- |
| ワークフローの書き方 | [actionlint](https://github.com/rhysd/actionlint)。対応していない書き方は [actionlint.yaml](../actionlint.yaml) で対象から外す |
| シェルスクリプトの書き方 | [shellcheck](https://www.shellcheck.net/) |
| スクリプトの試験 | [scripts/](../scripts/README.md) の各フォルダと `.claude/hooks/` の `tests/test-*.sh` |
| 文書のリンク切れと、`docs/` の目次への載せ忘れ | [check-docs.sh](../scripts/ci/check-docs.sh) |
| アプリのビルドとテスト | `./gradlew build`。JDK は `mise.toml` の版（[setup-toolchain](../actions/setup-toolchain/README.md)） |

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
