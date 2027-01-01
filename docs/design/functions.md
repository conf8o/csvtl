# 基本関数

## column/1

`column(name)` は入力行を受け取り、指定したカラムの値を返す関数を生成する。Elixir で表すと次の関数に相当する。

```elixir
def column(name) do
  fn record -> Map.fetch!(record, name) end
end
```

[resolve](transformation.md#resolve) の第2引数に渡すと、入力行ごとに値を取得する。

```elixir
resolve "金額", column("利用金額")
```

## Elixir の関数

値の加工には Elixir の関数をそのまま使う。例えば、店名の前後の空白は `String.trim/1` で取り除ける。

```elixir
resolve "店名", column("利用店名・商品名") do
  shop -> String.trim(shop)
end
```

## outcome/1

加工ブロックでは、選ばれた節の最後の式が出力値を決める。出力値を明示したい箇所には `outcome` を付けられる。式の数に関係なく省略でき、同じブロックの中でも自由に選べる。

```elixir
resolve "分類", column("店名") do
  "書店" -> "本"
  "スーパー" -> outcome "食料品"
  shop ->
    name = String.trim(shop)
    String.upcase(name)
end
```

`outcome` は通常の値を `{:ok, value}` に包む関数。既存の `{:ok, value}` と `{:error, reason}` はそのまま返す。呼び出した後に式が続く場合は、その式も実行される。
