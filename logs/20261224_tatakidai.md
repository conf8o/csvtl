# **CSV変換DSL 設計メモ**

## **1. 背景・目的**

家計簿アプリの基盤として、クレジットカードや銀行など、各サービスが提供するCSVを共通形式に変換するためのDSLを開発する。

家計簿固有のドメイン知識には依存せず、任意のCSV形式から別のCSV形式への変換を記述できる汎用的なDSLとする。

## **2. 基本方針**

- ElixirのマクロでCSV変換を宣言できるようにする。
- 宣言的で簡潔な構文を目指す。
- 独自のパーサーや評価器の実装は極力避け、既存機能を活用する。
- 宣言名は `rakuten_header` のように変数と同じ書き方にする。CSVの列名は文字列リテラルとして扱う。
- 日本語を含むCSVの列名をそのまま記述できるようにする。

## **3. 基本的なキーワード**

| キーワード       | 役割              |
| ----------- | --------------- |
| `header`    | CSVのヘッダー・列構造の宣言 |
| `source`    | CSVフォーマットの宣言    |
| `transform` | ソース間の変換の宣言      |
| `encoding`  | 文字コードの指定        |
| `delimiter` | 区切り文字の指定        |
| `from`、`to` | 変換元と変換先の指定       |
| `col`       | 変換元の列の参照        |

`header`、`source`、`transform` はDSLで定義するマクロの候補。`col` は現在の入力行から値を取り出す関数またはマクロとして考える。

## **4. 構文案**

### **header**

CSVのヘッダーを宣言する。

```elixir
header rakuten_header, [
  "利用日",
  "利用店名・商品名",
  "利用金額"
]

header transaction_header, [
  "date",
  "description",
  "amount",
  "account"
]
```

- CSV上の列名をそのまま記述する。
- 列名は文字列リテラルとする。
- リストに並べた順を列の順序として扱う。
- マクロは `rakuten_header` を識別子の構文木として受け取り、後続の宣言から同じ名前で参照できるようにする。

### **source**

CSVのフォーマットを宣言する。

```elixir
source rakuten,
  encoding: "CP932",
  delimiter: ",",
  header: rakuten_header

source transaction,
  encoding: "UTF-8",
  delimiter: ",",
  header: transaction_header
```

- 特定のCSVファイルではなく、CSVの形式を表現する。
- 入力と出力を区別せず、同じ `source` として扱う。
- `header:` にヘッダーの宣言名を指定する。

### **transform**

ソース間の変換を宣言する。

```elixir
transform from: rakuten, to: transaction do
  %{
    "date" => parse_date(col("利用日"), "yyyy/MM/dd"),
    "description" => col("利用店名・商品名"),
    "amount" => -parse_int(col("利用金額")),
    "account" => "楽天カード"
  }
end
```

- `from:` と `to:` に変換元と変換先の `source` の名前を指定する。
- `do` ブロックに、変換先の列名と値を求める式の対応をマップで記述する。
- `col` で入力行の列を参照し、Elixirの関数や演算子で値を計算する。`parse_date` と `parse_int` は変換用の補助関数の例。
- 出力順序は変換先のヘッダー定義に従う。

## **5. 全体の構文例**

区切り文字の既定値をカンマとした場合の例。

```elixir
header rakuten_header, [
  "利用日",
  "利用店名・商品名",
  "利用金額"
]

header transaction_header, [
  "date",
  "description",
  "amount",
  "account"
]

source rakuten,
  encoding: "CP932",
  header: rakuten_header

source transaction,
  encoding: "UTF-8",
  header: transaction_header

transform from: rakuten, to: transaction do
  %{
    "date" => parse_date(col("利用日"), "yyyy/MM/dd"),
    "description" => col("利用店名・商品名"),
    "amount" => -parse_int(col("利用金額")),
    "account" => "楽天カード"
  }
end
```
