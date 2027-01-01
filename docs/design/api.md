# CSV の変換 API

`definition` は [CSV 定義](csv.md)、`rule` は [変換定義](transformation.md) を表す。

| 呼び出し | 全セルが有効 | 不正なセルあり | 処理全体のエラー |
| --- | --- | --- | --- |
| `Csvtl.parse(text, definition)` | `{:ok, data}` | `{:invalid, data}` | `{:error, reason}` |
| `Csvtl.transform(data, rule)` | `{:ok, converted_data}` | `{:invalid, converted_data}` | `{:error, reason}` |
| `Csvtl.transform(text, rule)` | `{:ok, converted_text}` | `{:invalid, converted_data}` | `{:error, reason}` |

`:invalid` の場合も全行を入力順に保持する。不正なセルの理由と元の値は `%Csvtl.InvalidValue{}` から取得できる。明細が0件の表は `:ok` になる。書き出し専用の [unparse/1](#unparse1) は `:ok` と `:error` を返す。

## parse/2

CSV 文字列を定義に従って読み取る。定義した列名がヘッダーにないなど、表を作れない場合は `{:error, reason}` を返す。

`:ok` と `:invalid` が返す CSV データには定義の `options` と `columns` に加えて、入力順に並んだ行のマップが `rows` に入る。

例えば、`header_line 1` と日付書式 `yyyy/mm/dd` を明示した定義を使う。ヘッダーが `利用日,利用金額` で、明細が `2026/01/02,1200` と `2026/02/30,500` の場合、2行目の日付が存在しないため `{:invalid, data}` を返す。`data` は次の形になる。

```elixir
%{
  options: [header_line: 1],
  columns: [
    %{name: "利用日", type: :date, rules: [format: "yyyy/mm/dd"]},
    %{name: "利用金額", type: :integer, rules: []}
  ],
  rows: [
    %{"利用日" => ~D[2026-01-02], "利用金額" => 1200},
    %{
      "利用日" => %Csvtl.InvalidValue{reason: :invalid_date, raw: "2026/02/30"},
      "利用金額" => 500
    }
  ]
}
```

各列には型変換済みの値を直接格納する。パースに文字列を変換し、不正なセルがあれば明細番号、列名、理由、元の値を取り出す例。

```elixir
case Csvtl.transform(text, Card.rakuten_normalize()) do
  {:ok, csv} ->
    {:ok, csv}

  {:invalid, data} ->
    cells =
      for {row, index} <- Enum.with_index(data.rows, 1),
          {name, %Csvtl.InvalidValue{} = cell} <- row do
        {index, name, cell.reason, cell.raw}
      end

    {:invalid, cells}

  {:error, reason} ->
    {:error, reason}
end
```

## unparse/1

CSV データの `columns` にある宣言順と書式で CSV 文字列を生成し、`{:ok, text}` を返す。`header_line` は読み取り時だけに使い、出力のヘッダーは常に1行目に書く。

行エラーが残っている場合や出力値の型が合わない場合は `{:error, {:row_errors, errors}}` を返す。`errors` は `{明細番号, エラー内容}` のリストで、ヘッダーを除く先頭の明細を1とする。不正値を含む行はそのまま返す。書き出し時に検証に失敗した場合、該当セルは `%Csvtl.InvalidValue{}` になり、ほかのセルには書式適用後の文字列が入る。
