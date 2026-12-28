# 図の書き方の見本

題材は、架空の会議室予約システムです。見本の業務の内容は、実際のモデルに使いません。

## システム関連図

人は丸、作るシステムは太い枠、外部システムは四角で書きます。線には、何をするかを書きます。

```mermaid
flowchart LR
    employee(["社員"])
    system["会議室予約システム"]
    mail["メール配信サービス"]
    employee -->|会議室を予約する| system
    system -->|予約の知らせを送る| mail
    style system stroke-width:4px
```

## ユースケース図

Mermaid に専用の書き方がないので、フローチャートで代用します。操作は角の丸い四角で書き、システムの枠の中に置きます。

```mermaid
flowchart LR
    employee(["社員"])
    batch(["毎日のバッチ"])
    subgraph system["会議室予約システム"]
        reserve("予約する")
        cancel("予約を取り消す")
        expire("使われなかった予約を閉じる")
    end
    employee --> reserve
    employee --> cancel
    batch --> expire
```

## オブジェクト図

Mermaid に専用の書き方がないので、クラス図で代用します。1つの箱が1件のデータで、属性には実際の値を書きます。

```mermaid
classDiagram
    class reservation1["予約（1件目）"] {
        予約番号 = R-001
        開始 = 10時
        終了 = 11時
        状態 = 予約済み
    }
    class room1["会議室（1件目）"] {
        会議室番号 = A-1
        定員 = 6人
    }
    reservation1 --> room1
```

## ドメインモデル図

集約ごとに `namespace` で囲みます。線の両端の数字は多重度で、`"0..*"` は「0件以上」です。`note` は `namespace` の外に書きます。

```mermaid
classDiagram
    namespace 予約の集約 {
        class Reservation["予約 Reservation"] {
            予約番号
            時間帯
            状態
        }
        class Attendee["参加者 Attendee"] {
            社員番号
        }
    }
    namespace 会議室の集約 {
        class Room["会議室 Room"] {
            会議室番号
            定員
        }
    }
    Reservation "1" *-- "1..*" Attendee : 参加する
    Reservation "0..*" --> "1" Room : 会議室番号で参照する
    note for Reservation "参加者は、定員を超えない\n終了は、開始より後"
```
