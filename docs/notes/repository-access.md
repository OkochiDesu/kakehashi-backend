# Issue と PR を作れる人の制限

- 最後に確認した日: 2026-12-19

public リポジトリでは、初期設定のままだと誰でも Issue と PR を作れます。このリポジトリでは、書き込み権限のある人（リポジトリに招待した人）だけに制限しています。

制限の値は、[setup-repository.sh](../../.github/scripts/setup-repository/setup-repository.sh) が `COLLABORATORS_ONLY`（招待した人だけ）に決めています。画面だけで変えると、次に誰かが `--apply` を付けて実行したときに、`COLLABORATORS_ONLY` に戻ります。変えるときは、「[設定を変える](#設定を変える)」の手順で行います。

## 画面で見る場所

今の値は、リポジトリの Settings > General > Features で見られます。

| 画面の項目 | 決めた値 |
| --- | --- |
| Issues の「Creation allowed by」 | Collaborators only |
| Pull requests の作成できる人 | Collaborators only |

人を招待するときは、Settings > Collaborators で追加します。制限の値は変えません。

## 設定を変える

制限の値は、次の順に変えます。

1. `setup-repository.sh` の、決めた値（`create_policy`）と、直すときに GitHub へ送る内容（`limit_creation` の中の `updateRepository`）の両方を直し、PR で確認する
2. マージした後に、リポジトリの管理者が、スクリプトを `--apply` を付けて実行する（[実行の仕方](new-repository.md#3-スクリプトで設定を作る)）

`updateRepository` は、`create_policy` に関係なく、中に書かれた値を送ります。`create_policy` だけを変えると、設定は変わらないのに「直した」と表示されます。

## 設定を確かめる

`setup-repository.sh` を `--apply` なしで実行すると、設定を変えずに、決めた値との違いを調べられます（[実行の仕方](new-repository.md#3-スクリプトで設定を作る)）。

この2つの設定だけを調べるときは、次のコマンドを使います。どちらも `COLLABORATORS_ONLY` と出れば設定済みです。

```bash
gh api graphql -F owner="{owner}" -F name="{repo}" -f query='query($owner:String!,$name:String!){repository(owner:$owner,name:$name){issueCreationPolicy pullRequestCreationPolicy}}'
```

## この設定で制限されないもの

- Issue や PR を見ること
- PR にコメントすること。外部の人のコメントを、そのまま Claude への指示として扱わない

## 参考

- [Issue の作成の制限（GitHub Changelog）](https://github.blog/changelog/2026-06-29-restrict-issue-creation-to-collaborators-only/)
- [PR の作成の制限（GitHub Changelog）](https://github.blog/changelog/2026-02-13-new-repository-settings-for-configuring-pull-request-access/)
