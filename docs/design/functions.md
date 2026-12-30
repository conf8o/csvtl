# 基本関数

## column/1

`column(name)` は入力行を受け取り、指定したカラムの値を返す関数を生成する。Elixir で表すと次の関数に相当する。

```elixir
def column(name) do
  fn row -> Map.fetch!(row, name) end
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

## return/1

`return value` は値を成功結果 `{:ok, value}` に包む関数。括弧を省略して書ける。呼び出した後も処理は続くので、結果を返したい節の最後に置く。

```elixir
resolve "店名", column("利用店名・商品名") do
  shop -> return String.trim(shop)
end
```

## format_date/2

`format_date(date, format)` は日付を文字列に変換した結果を返す。例えば `format_date(~D[2026-01-02], "yyyy/mm/dd")` は `{:ok, "2026/01/02"}` を返す。`text` 型の出力列に使う場合は、そのまま加工ブロックの最後に書く。

```elixir
resolve "表示日", column("利用日") do
  date -> format_date(date, "yyyy/mm/dd")
end
```

[日付型](types.md#日付型) と同じ2種類の書式を指定できる。未対応の書式には `{:error, :invalid_format}`、対象外の日付（ISO 暦の年 0000〜9999 の `Date` 以外）には `{:error, :invalid_date}` を返す。
