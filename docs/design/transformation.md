# transformation — 変換定義

`transformation` は入力行ごとに出力行を作る変換に名前を付ける。
`from` に変換元、`to` に変換先の[CSV 定義](csv.md)を指定する。

```elixir
transformation rakuten_normalize do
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

## resolve

第1引数に出力カラム名を書く。各 `resolve` は同じ型変換済みの入力行を参照し、独立して値を決める。

- **転記** — 第2引数に [column/1](functions.md) を指定し、ブロックを省略すると、取得した値をそのまま使う。
- **加工** — ブロックを付けると、取得した値を `->` の左辺で受け取り、右辺の式の結果を出力する。
- **分岐** — 複数の節を書くと、上から順にパターンとガードを評価し、最初に一致した節の結果を使う。
- **入力行全体の参照** — 第2引数を省略すると、カラム名をキーとする Map をブロックに渡す。上の「摘要」では店名と金額を組み合わせている。

「取引区分」は入力行全体に対するパターンマッチでも定義できる。

```elixir
resolve "取引区分" do
  %{"利用金額" => 0} -> "無料"
  %{"利用金額" => amount} when amount < 0 -> "返金"
  _ -> "支払い"
end
```

### 加工ブロックの戻り値

`resolve` は通常の値と Result の両方を受け取る。通常の値はそのまま出力列の値になる。[return/1 や format_date/2](functions.md) が返す `{:ok, value}` は中の値を取り出して使う。すでに Result を返す式に `return` を付けると結果が二重に包まれる。

`{:error, reason}` を受け取ると、`Csvtl.transform_row/2` は出力列名と理由を含む `ArgumentError` を送出する。`Csvtl.transform/3` もその時点で停止する。成功時は従来どおり、前者はマップ、後者は CSV 文字列を返す。
