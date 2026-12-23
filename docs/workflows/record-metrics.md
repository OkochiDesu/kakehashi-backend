# 評価の記録（record-metrics.yml）

マージされた PR ごとに、AI の作業の評価に使う数字を記録する [record-metrics.yml](../../.github/workflows/record-metrics.yml) の、流れ、数え方、設計の理由です。

```mermaid
flowchart TD
    C["Claude を動かす4つのワークフロー"] -->|"使用量のファイル\n（成果物、30日）"| A
    G["GitHub の PR、CI、返信"] --> A["ジョブ: collect\n(読み取りのみ)\nPR ごとに数える"]
    T(["毎日10時\nor 手動実行"]) --> A
    A -->|数字のファイルだけを渡す| S["ジョブ: save\nmetrics ブランチに残す"]
    A -->|数字のファイルだけを渡す| L["ジョブ: send\n(Langfuse の鍵)\nLangfuse に送る"]
```

## 数え方

`kakehashi-ai[bot]` が作った PR だけを数えます。

| 名前 | 数えるもの |
| --- | --- |
| `made_by` | 自動実装の PR なら `auto`、手元の Claude の PR なら `local` |
| `human_findings` | 人間の指摘の数。人間のコメントの後に、AI がコミットを書いて返信したもの |
| `human_questions` | 人間のコメントのうち、ファイルを変えなかったもの |
| `ai_findings` | AI レビューが、行かファイルに付けた指摘の数 |
| `first_ci_passed` | PR を作った後の最初の CI が成功したか。やり直した CI は、1回目の結果を使う |
| `fix_pushes` | 自動修正が push した回数 |
| `ai_questions` | AI が「確認させてください」と返して止まった回数 |
| `manual_commits` | 人間のコミットと、自動実装の PR を手元の Claude が直したコミットの数 |
| `hours` | かかった時間。自動実装は Issue の登録から、手元は PR の作成から、マージまで |
| `usage`、`cost_usd` | Claude の使用量。API の料金に換算した額で、実際の請求ではない |

- `auto` と `local` は分けて比べます。手元の PR は会話の中で直してから作るので、指摘が少なく出るためです。
- 使用量に、手元の Claude の分は入りません。数えられなかった項目は、0 ではなく空（`null`）にします。

## 設計の理由

| 決めたこと | 理由 |
| --- | --- |
| Claude の動きを直接送らず、後から数字だけを送る | Langfuse の鍵を、Claude が動くジョブに渡さないため（[infra-0021](../adr/infra-0021-record-metrics.md)） |
| `metrics` ブランチにも残す | Langfuse の無料の範囲で見られるのは30日分のため。使用量の成果物も30日で消える |
| 書き込みと送信のジョブを分ける | リポジトリに書き込む権限と、Langfuse の鍵を、同じジョブに持たせないため |
| 毎日まとめて数える | PR のイベントで動くワークフローは PR の版を使うので、`main` に限った Environment の鍵を使えないため |

## 手動で動かすとき

Actions の「Daily - Record metrics」の「Run workflow」を使います。

| したいこと | `days` | `resend` |
| --- | --- | --- |
| 過去の PR をまとめて記録する | `400` | オフ |
| 数え方を変えた後に、記録し直す | 直したい日数 | オン |

数え直しても、`metrics` ブランチの使用量は消えません。記録済みの使用量と、残っている成果物を合わせ、同じものは1回だけ数えます。
