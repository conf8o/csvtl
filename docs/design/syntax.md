# 基本文法

CSVTL は、CSV の構造と変換処理を宣言的に記述する Elixir 向けの DSL である。

[header](header.md) でカラム名と[型](types.md)を定義し、[transform](transform.md) で入力行から出力行を作る方法を定義する。

```elixir
header rakuten do
  date "利用日"
  text "利用店名・商品名"
  integer "利用金額"
end
```

基本文法は Elixir に準拠する。宣言の本体は `do ... end` で囲む。
`rakuten` のような宣言の識別子は引用符なしで書き、CSV のカラム名は日本語を含めて文字列で書く。

値の取得には [column/1](functions.md) を使う。値の加工には Elixir の式、関数、パターンマッチ、ガードを利用できる。
