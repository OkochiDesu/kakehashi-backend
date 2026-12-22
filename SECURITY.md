# セキュリティポリシー

## 脆弱性の報告

脆弱性を見つけたときは、公開の Issue や Pull Request に書かないでください。直る前に攻撃の方法が知られてしまうためです。

次の手順で、非公開で報告してください。

1. [Security タブ](https://github.com/OkochiDesu/kakehashi-backend/security)を開く。
2. 「Report a vulnerability」を押す。
3. フォームに、脆弱性の内容と再現の手順を書いて送る。

[非公開の報告のフォームを直接開く](https://github.com/OkochiDesu/kakehashi-backend/security/advisories/new)

報告の流れは次のとおりです。

```mermaid
flowchart TD
    A["脆弱性を見つける"] --> B{"main の最新のコードにあるか"}
    B -- ない --> X["対象外（下の「対象」を参照）"]
    B -- ある --> C["Security タブから非公開で報告する"]
    C --> D["リポジトリの持ち主が内容を確認する"]
```

## 対象

対象は、`main` ブランチの最新のコードだけです。それ以外のブランチと、過去のコミットは対象にしません。
