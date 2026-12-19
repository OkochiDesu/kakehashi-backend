---
name: adr
description: 設計判断の記録（ADR）を docs/adr/ に書くための手順。ADR の作成・更新・却下・廃止・置き換えを頼まれたとき、または、後から変えにくく、複数の選択肢を比べて決めた判断（構成、CI、テスト環境、コードの構造、共通処理、ライブラリなど）がまとまったときに使う。すぐに戻せる小さな変更や、選択肢がなかった判断には使わない。
---

# ADR の書き方

1. [docs/adr/README.md](../../../docs/adr/README.md) を読み、「書く基準」を満たすか確かめる。満たさなければ ADR を作らず、理由を伝える。ADR を頼まれていないときは、作らずに提案だけする。
2. 同じ判断や、置き換えることになる判断の ADR がないか、一覧で確かめる。
3. 分類（`infra` か `impl`）を選び、その分類で一番大きい番号に1を足したファイル名で、[template.md](template.md) をコピーして埋める。
4. 会話、Issue、リポジトリのファイルで確かめられることだけを書く。
   - 実際に検討した選択肢だけを書き、選ばなかった理由も書く。
   - 選んだものの悪い点も「影響」に書く。
   - まだ決まっていない判断は、状態を「提案」にする。
   - 秘密情報と個人情報（メールアドレスなど）は書かない。
5. 文章は tech-writing スキルに従う。長さは、読むのに2〜3分で済む程度にする。
6. README の一覧に追加する。判断を置き換えたときは、古い ADR の状態も「置き換え」に変える。状態の使い分けは README に従う。

## 参考にしたもの

書く基準は [mattpocock/skills](https://github.com/mattpocock/skills) の `domain-modeling`（MIT）、古い ADR を残す方法は [addyosmani/agent-skills](https://github.com/addyosmani/agent-skills) の `documentation-and-adrs`（MIT）を参考にした。
