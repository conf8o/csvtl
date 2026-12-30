# 基本文法

CSVTL は、CSV の構造と変換処理を宣言的に記述する Elixir 向けの DSL である。

[csv](csv.md) でカラム名と[型](types.md)を定義し、[transformation](transformation.md) で入力行から出力行を作る方法を定義する。

```elixir
csv rakuten do
  date "利用日"
  text "利用店名・商品名"
  integer "利用金額"
end
```

基本文法は Elixir に準拠する。宣言の本体は `do ... end` で囲む。
`rakuten` のような宣言の識別子は引用符なしで書き、CSV のカラム名は日本語を含めて文字列で書く。

日付列には [書式](csv.md#日付の書式) を指定できる。加工ブロックでは必要に応じて [outcome](functions.md#outcome1) で出力値を明示できる。

値の取得には [column/1](functions.md) を使う。値の加工には Elixir の式、関数、パターンマッチ、ガードを利用できる。

## 変換の実行

`Card` モジュールで宣言した `rakuten_normalize` を使う場合、アプリケーションは
引数なしの関数から変換規則を取得し、入力 CSV 文字列とともに [Csvtl.transform/2](api.md#transform2) に渡す。

```elixir
Csvtl.transform(csv, Card.rakuten_normalize())
```
