# ドメインモデルの書き方

`docs/domain/` の図と用語集を書くときのルールです。「CI」の印が付いたものは、[check-domain-model.sh](../../.github/scripts/ci/check-domain-model.sh) が調べます。「CI（目次）」の印は、[check-docs.sh](../../.github/scripts/ci/check-docs.sh) が調べます。

## 決め方

- 図の内容は、人間が決めます。AI は案と質問を出し、確かめた内容だけを `docs/domain/` に書きます。
- 推測したことは書かず、「質問」に移します。
- 作り方の手順とひな形は、[domain-modeling スキル](../../.claude/skills/domain-modeling/SKILL.md)にあります。誤字の直しのほかは、手順に従います。

## 置き場所

| 置くもの | 場所 |
| --- | --- |
| システム関連図 | `docs/domain/system-context/<名前>.md` |
| ユースケース図 | `docs/domain/use-cases/<名前>.md` |
| オブジェクト図 | `docs/domain/object-examples/<名前>.md` |
| ドメインモデル図 | `docs/domain/domain-models/<名前>.md` |
| 用語集 | `docs/domain/glossary.md` |

- 上の場所のほかには、ファイルを置きません（CI）。名前には、英語の小文字、数字、`-` だけを使います（CI）。
- 1つのファイルには、「アカウント」「経歴」のような業務のまとまりを1つだけ書きます。
- 同じ業務の図は、どのフォルダでも同じファイル名にします（例: `use-cases/account.md` と `domain-models/account.md`）。
- 図か用語集を足したら、[docs/domain/README.md](../domain/README.md) の「図の一覧」に、リンクで載せます（CI（目次））。

## 書き方

- 図は Mermaid で書きます（CI）。画像は置きません。
- 次の見出しは、必ず書きます（CI）。ほかの見出しは、書くことがなければ省きます。

| 図 | 必ず書く見出し |
| --- | --- |
| システム関連図 | 使う人と外部システム |
| ユースケース図 | 操作 |
| オブジェクト図 | 判断に迷う例 |
| ドメインモデル図 | 守るルール、集約の範囲 |

- 言葉は、用語集のものを使います。新しい言葉が出たら、同じ PR で用語集に足します。
- ボードと違う内容にしたときは、「ボードとの違い（意図したもの）」に理由を書きます。

## 書かないもの

誰でも読める場所なので、次のものは書きません。

- Miro のボードの URL（CI）
- 実在の人や会社の名前、秘密情報。具体例には、架空の値を使います。
