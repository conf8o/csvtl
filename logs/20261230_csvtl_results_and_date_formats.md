# 変換規則の Result と日付の書式

[CSV の構造定義](../docs/design/csv.md) と [変換定義](../docs/design/transformation.md) の拡張案。変換定義を書く人には、結果のタプルの形を覚えなくても、何を変換して何が返るのかが読めるようにしたい。以下の構文は検討案。

## `date` 型に読み書きする書式を指定する

入力側の `date` 宣言は読み取り方を表し、出力側の `date` 宣言は書き出し方を表す。処理中は日付を `Date` として扱う。次の例では `YYYY/MM/DD` を読み、`YYYY-MM-DD` に揃える。

```elixir
csv card_statement do
  date "利用日", format: "%Y/%m/%d"
end

csv household_entries do
  date "日付", format: "%Y-%m-%d"
end

transformation normalize do
  from card_statement
  to household_entries

  resolve "日付", column("利用日")
end
```

書式を省略した `date` は既存の `YYYY-MM-DD` を引き続き使う案。書式の指定自体が不正なら宣言側の誤りとして知らせる。CSV の値が書式に合わない、または存在しない日付なら、その明細の変換エラーにする。

## 加工関数の Result と `return`

`resolve` の加工ブロックは原則として Result を返す案。csvtl が提供する `format_date(date, "%Y/%m/%d")` は、日付を指定書式の文字列にして Result で返す。日付を `text` 型の摘要に埋めるなど、変換規則の中で日付の文字列が必要なときに使う。`date` 型の列同士の転記は、列の書式宣言だけで書ける。

加工ブロックで `String.trim/1` のような関数から通常の値を受け取ったときは、`return` で成功結果を明示できる。

```elixir
resolve "摘要", column("利用店名・商品名") do
  shop -> return(String.trim(shop))
end
```

この `return(value)` はモナドの `return` と同じ役割で、値を成功結果に包む。呼んだ位置で関数を途中終了する動作は持たない。`format_date` が返す Result はそのまま加工ブロックの結果にする。`return(format_date(...))` と書くと Result 自体を成功値として包むことになる。

`return` は通常の値を返す箇所を見つけやすくする一方で、Elixir の最後の式が返る仕組みは残る。すべての加工ブロックで終端を明示したい場合は、成功値を包む `return` とは別に、Result をそのまま返す構文が必要かを考える。

既存の加工ブロックは通常の値を返せる。Result を必須にする範囲は加工ブロックを候補とし、既存の定義のために一時的に両方を受ける移行期間が必要かを確認する。ブロックのない `resolve "日付", column("利用日")` のような転記は、そのまま書ける形を候補にする。
