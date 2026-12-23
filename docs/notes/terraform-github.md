# GitHub の設定を Terraform で変える

- 最後に確認した日: 2026-12-23

リポジトリの機能、`main` の保護、Environment などの GitHub の設定は、[infra/github/](../../infra/github/) のファイルで管理しています。**画面で変えると、次の `apply` で元に戻ります。** 変えるときは、ファイルを直して PR を作り、マージした後に手元で適用します。

## 管理しているもの

| ファイル | 設定 |
| --- | --- |
| [repository.tf](../../infra/github/repository.tf) | リポジトリの機能、マージの方法、Secret scanning、Dependabot の通知と脆弱性の更新、Pages |
| [actions.tf](../../infra/github/actions.tf) | 使ってよい Action の一覧、標準のトークンの権限 |
| [environments.tf](../../infra/github/environments.tf) | Environment と、使えるブランチ（`main` だけ） |
| [rulesets.tf](../../infra/github/rulesets.tf) | 「main の保護」と「人間の承認」 |
| [imports.tf](../../infra/github/imports.tf) | 今ある設定を state に取り込む指定 |

シークレットの値、変数、Terraform が対応していない設定は、[別のリポジトリに同じ構成を作る手順](new-repository.md)にまとめています。

## 設定を変える

適用には、リポジトリの管理者の `gh` のログインが必要です。鍵の登録は要りません。

1. `infra/github/` のファイルを直し、差分を確かめてから PR を作る

   ```bash
   cd infra/github
   mise trust && mise install   # 初めてのときだけ
   mise exec -- terraform init  # 初めてのときと、provider の版を変えたとき
   mise exec -- terraform fmt
   mise exec -- terraform plan
   ```

2. PR をマージし、`main` を手元に取り込む
3. 適用する。表示された差分が PR のとおりなら `yes` と入力する

   ```bash
   mise exec -- terraform apply
   ```

手元の Claude Code に頼むこともできます。Claude は、`plan` の結果を見せて、人間の了解を得てから適用します。

## 設定が変わっていないかを確かめる

`plan` を実行し、`No changes.` と出れば、GitHub の設定はファイルと同じです。画面で変えた設定があれば、差分に出ます。

## state をなくしたとき

state（`terraform.tfstate`）は手元の `infra/github/` にだけあり、Git には入りません。なくしたときや、別の端末で始めるときは、`terraform init` の後に `terraform apply` を実行します。[imports.tf](../../infra/github/imports.tf) が、今の設定を取り込み直します。

取り込みだけなら、`plan` の最後の行は `20 to import, 0 to add, 0 to change, 0 to destroy` になります。追加、変更、削除が0でなければ、適用せずに差分を調べます。

## 注意

- 変数 `AUTO_MERGE` は管理していません。急いで止めた自動マージが、`apply` でオンに戻るのを防ぐためです。
- 2人以上で同時に適用しません。state を共有していないので、片方の変更がもう片方に伝わりません。
- リポジトリと Environment は、消す指定をしても Terraform が止めます。Environment を消すと、中の鍵も消えるためです。

## 参考

- [GitHub provider の説明（Terraform Registry）](https://registry.terraform.io/providers/integrations/github/latest/docs)
