# Claude 用の GitHub App

- 最後に確認した日: 2026-12-19

`kakehashi-ai` は、Claude が GitHub に投稿するときの身分として使う GitHub App です。App の権限で投稿すると、人間のアカウントではなく `kakehashi-ai[bot]` と表示されます。

今は App を作っただけで、Claude はまだこの App を使っていません。

## 仕組み

1. App の秘密鍵で、App 本人であることを証明する
2. GitHub から、1時間だけ使えるトークンを受け取る
3. そのトークンで push、PR の作成、コメントを行う

秘密鍵に期限はなく、持っている人は App になりすませます。トークンより厳重に扱います。

## 作り方

1. [App の作成画面](https://github.com/settings/apps/new)で次のとおり入力し、「Create GitHub App」を押す

   | 項目 | 設定 |
   | --- | --- |
   | Webhook の「Active」 | オフ |
   | Contents、Issues、Pull requests | Read and write |
   | Actions | Read-only |
   | そのほかの権限 | No access |
   | インストールできる場所 | Only on this account |

2. 左のメニューの「Credentials」>「Key pairs」>「New key」で、秘密鍵（`.pem`）をダウンロードする
3. 左のメニューの「Install App」で、「Only select repositories」を選び、`kakehashi-backend` だけにインストールする

秘密鍵は、リポジトリのフォルダに置かず、チャットや Issue にも貼りません。

## つまずいた点

- **秘密鍵を作る場所が見つからない**: 「General」の画面にはない。古い説明には「Private keys」の「Generate a private key」と書かれているが、今は「Credentials」の中にある。
- **App の権限では `.github/workflows/` を変更できない**: 「Workflows」の権限を付けていないため。AI だけでワークフローを変えられないように、意図して外している。

## 参考

- [秘密鍵の管理（GitHub Docs）](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/managing-private-keys-for-github-apps)
- [自分の App のインストール（GitHub Docs）](https://docs.github.com/en/apps/using-github-apps/installing-your-own-github-app)
