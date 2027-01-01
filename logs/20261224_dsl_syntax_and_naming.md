# CSVTL の構文と命名

## 2026-12-24 列名のリストとマップを使う初案

### 1. 背景・目的

家計簿アプリの基盤として、クレジットカードや銀行など、各サービスが提供するCSVを共通形式に変換するためのDSLを開発する。

家計簿固有のドメイン知識には依存せず、任意のCSV形式から別のCSV形式への変換を記述できる汎用的なDSLとする。

### 2. 基本方針

- ElixirのマクロでCSV変換を宣言できるようにする。
- 宣言的で簡潔な構文を目指す。
- 独自のパーサーや評価器の実装は極力避け、既存機能を活用する。
- 宣言名は `rakuten_header` のように変数と同じ書き方にする。CSVの列名は文字列リテラルとして扱う。
- 日本語を含むCSVの列名をそのまま記述できるようにする。

### 3. 基本的なキーワード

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

### 4. 構文案

#### header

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

#### source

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

#### transform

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

### 5. 全体の構文例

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

## 2026-12-25 実装言語の選定

CSV変換DSLの実装言語はElixirとする。採用理由は、Elixirの構文とマクロを使って、変換の意図が読み取れる宣言を定義しやすいことにある。

たとえば、出力列とその値を求める式の対応を、ひとまとまりの宣言として書ける。マクロはその宣言を構文木として受け取り、列名の重複を検査したり、行ごとに実行する関数へ展開したりできる。値の計算には通常のElixirの関数や演算子を使える。

目指すのは、宣言的で簡潔な構文と、意味が明瞭な記号の組み合わせ。具体的な記法は、変換の定義と連鎖の例を比較して決める。

[Elixir公式ガイドのマクロ解説](https://hexdocs.pm/elixir/macros.html)

## 2026-12-25 型付きの列と `resolve` を使う案

### header

```elixir
header rakuten do
  date "利用日"
  text "利用店名・商品名"
  integer "利用金額"
end

header transaction do
  date "利用日"
  text "店名"
  text "ジャンル"
  integer "金額"
  text "取引区分"
  text "摘要"
end
```

### transform

```elixir
transform rakuten_normalize do
  from rakuten
  to transaction

  resolve "利用日", column("利用日")

  # 関数のように値を受け取って加工する
  resolve "店名", column("利用店名・商品名") do
    shop -> String.trim(shop)
  end

  resolve "ジャンル", column("利用店名・商品名") do
    shop ->
      if String.contains?(shop, ["セブン-イレブン", "ローソン", "ファミリーマート"]) do
        "コンビニ"
      else
        "雑費"
      end
  end

  resolve "金額", column("利用金額")

  # case のようにパターンとガードで分岐する
  resolve "取引区分", column("利用金額") do
    0 -> "無料"
    amount when amount < 0 -> "返金"
    _ -> "支払い"
  end

  # 第2引数を省略すると、入力行全体を受け取る
  resolve "摘要" do
    row ->
      shop = String.trim(row["利用店名・商品名"])
      "#{shop}（#{row["利用金額"]}円）"
  end
end
```

「取引区分」も、入力行をそのままパターンマッチして書ける。

```elixir
resolve "取引区分" do
  %{"利用金額" => 0} -> "無料"
  %{"利用金額" => amount} when amount < 0 -> "返金"
  _ -> "支払い"
end
```

`column("利用金額")` は列名を先に受け取り、あとから入力行を渡すとその列の値を返す関数。

```elixir
def column(name) do
  fn row -> Map.fetch!(row, name) end
end
```

## 2026-12-26 型と列の対応に関する検討事項

### 型と入出力

- 空欄を空文字列と `nil` のどちらとして扱うか。型によって扱いを変えるか。
- 日付の入力形式と出力形式をどう指定するか。
- 型変換に失敗した行をどう扱うか。
- 追加の型として `float`、`decimal`、`boolean`、`time`、`datetime` が必要か。

### カラムの対応

- 入力 CSV にヘッダー定義にないカラムが含まれる場合、どう扱うか。
- 出力カラムに対応する `resolve` がない場合、どう扱うか。

## 2026-12-27 列の定義、変換規則、実行の命名

### 背景

csvtl では、ある CSV から列を選び、値を加工して、扱いやすい別の CSV を作る。
`convert` は信号やファイル形式の変換を連想させる。同じ処理を宣言時に
`transform`、実行時に `convert` と呼ぶと、両者の違いが分かりにくい。

[PR #4](https://github.com/conf8o/csvtl/pull/4) では、`transform` で規則を宣言し、
アプリケーションが `Csvtl.run(csv, Card.rakuten_normalize())` で実行する形にした。
引数なしの関数も括弧付きで呼び、戻り値の変換規則を渡す。

### 比較した候補

| 列の定義 | 変換規則 | 実行 | 読み方・気になる点 |
| --- | --- | --- | --- |
| `header` | `transform` | `run` | PR #4 の案。CSV のヘッダーから列の型まで想像できるか。 |
| `schema` | `transform` | `run` | 列名・型・順序をまとめてスキーマと呼ぶ。実行側はそのまま。 |
| `schema` | `transformer` | `transform` | 名詞で宣言し、動詞で実行する。規則自体が処理を行うようにも読める。 |
| `schema` | `trans` | `transform` | 宣言を短くできる。初見で略語の意味が伝わるか。 |
| `csv` | `trans` | `transform` | CSV に馴染みのある人が読みやすいか。データ本体との区別はつくか。 |
| `schema` | `mapping` | `transform` | 列の対応が明確。複数列から値を導出する規則も自然に表せるか。 |

### 決定

CSV Transformation Language の二つの名詞をそのまま宣言に使う。
`csv` で入出力の構造を、`transformation` でその間の変換規則を定義する。

```elixir
csv rakuten do
  integer "利用金額"
end

csv normalized do
  integer "金額"
end

transformation rakuten_normalize do
  from rakuten
  to normalized

  resolve "金額", column("利用金額")
end
```

- `csv` は列名・型・順序を含む CSV 全体の構造を指す。定義を書く人は、入出力の CSV に名前を付け、その名前を `from` と `to` で参照できる。
- `transformation` は変換規則そのものを表す。宣言の先頭に一度だけ書くので、長さよりも略語の解釈を要しないことを優先した。
- アプリケーションは動詞の `transform` で変換を実行する。呼び出しだけで CSV に何をするかが分かり、行単位の `transform_row/2` とも対応する。

```elixir
Csvtl.transform(csv, Card.rakuten_normalize())
```

PR #4 からの移行では `header` を `csv`、宣言の `transform` を `transformation`、
実行の `Csvtl.run/2` を `Csvtl.transform/2` に変更する。変換規則は引き続き値として渡せる。
