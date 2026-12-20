# .github/scripts/

[ai-implement.yml](../workflows/ai-implement.yml) が呼び出すシェルスクリプト。ワークフローには順番、権限、シークレットを書き、処理の中身はここに書きます。

| ファイル | 呼び出すジョブ | 内容 |
| --- | --- | --- |
| [read-issue.sh](read-issue.sh) | `implement`（Claude が動く前） | Issue を読み込む。回答欄が空なら止める |
| [publish.sh](publish.sh) | `publish` | 変更を検査し、コミットして PR を作る |
| [create-followups.sh](create-followups.sh) | `publish`（`publish.sh` から） | Claude の報告から確認用の Issue を作る |
| [tests/run.sh](tests/run.sh) | なし（手元で実行する） | 上の3つと、成果物の検査を試す |

## ここに出さない処理

`implement` ジョブで **Claude が動いた後**の処理は、ワークフローに直接書きます。Claude は作業フォルダのファイルを書き換えられるため、ここのスクリプトを呼ぶと、検査の中身を変えられるおそれがあります。`publish` ジョブは `main` を新しく取り出して動くので、この問題はありません。

## 試し方

変更したら実行します。`gh` を偽のコマンドに置き換えるので、GitHub には何も書き込みません。数秒で終わります。

```bash
bash .github/scripts/tests/run.sh
```
