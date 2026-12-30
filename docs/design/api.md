# CSV の変換 API

`definition` は [CSV 定義](csv.md)、`rule` は [変換定義](transformation.md) を表す。

| 呼び出し | 成功時の戻り値 | 失敗時の戻り値 |
| --- | --- | --- |
| `Csvtl.parse(text, definition)` | `{:ok, data}` | `{:error, reason}` |
| `Csvtl.transform(data, rule)` | `{:ok, converted_data}` | `{:error, reason}` |
| `Csvtl.transform(text, rule)` | `{:ok, converted_text}` | `{:error, reason}` |
| `Csvtl.unparse(data)` | `{:ok, text}` | `{:error, reason}` |

## parse/2

CSV 文字列を定義に従って読み取る。定義した列名がヘッダーにないなど、表を作れない場合は `{:error, reason}` を返す。

表を作れた場合は `{:ok, data}` を返す。 **CSV データ** には定義の `options` と `columns` に加えて、入力順に並んだ **行ごとの Result** が `rows` に入る。

例えば、`header_line 1` と日付書式 `yyyy/mm/dd` を明示した定義を使う。ヘッダーが `利用日,利用金額` で、明細が `2026/01/02,1200` と `2026/02/30,abc` の場合、`data` は次の形になる。

```elixir
%{
  options: [header_line: 1],
  columns: [
    %{name: "利用日", type: :date, rules: [format: "yyyy/mm/dd"]},
    %{name: "利用金額", type: :integer, rules: []}
  ],
  rows: [
    {:ok, %{"利用日" => ~D[2026-01-02], "利用金額" => 1200}},
    {:error, %{
      "利用日" => %{reason: :invalid_date, raw: "2026/02/30"},
      "利用金額" => %{reason: :invalid_integer, raw: "abc"}
    }}
  ]
}
```

成功行には型変換済みの値を格納する。失敗行には失敗した列だけを列名でまとめ、各セルの失敗理由を `reason`、型変換前の文字列を `raw` に残す。列数がヘッダーと異なる行は `{:error, :wrong_column_count}` とする。どちらの場合も後続の行を読み取る。

## transform/2

入力と同じ形式の値を `{:ok, value}` に包んで返す。変換全体が失敗した場合は `{:error, reason}` を返す。

- CSV データを渡すと、成功行に変換規則を適用し、入力の失敗行は同じ位置に残す。変換中に失敗した行も `rows` に残す。変換後の `options` と `columns` は出力定義 `rule.to` のものになる。
- CSV 文字列を渡すと、入力定義 `rule.from` でパースし、変換して書き出す。行エラーが残っていると書き出せないため、`{:error, reason}` を返す。

入力データの `columns` が `rule.from.columns` と異なる場合は `{:error, :incompatible_columns}`、出力列の変換規則が足りない場合は `{:error, {:missing_resolvers, names}}` を返す。加工結果の型が出力列に合わない場合は、その列のエラーに `{:expected, type}` を記録する。

失敗した行を確認したい場合は、書き出す前の CSV データを取得する。

```elixir
rule = Card.rakuten_normalize()

with {:ok, data} <- Csvtl.parse(text, rule.from),
     {:ok, converted} <- Csvtl.transform(data, rule) do
  for {:error, errors} <- converted.rows, do: errors
end
```

## unparse/1

CSV データの `columns` にある宣言順と書式で CSV 文字列を生成し、`{:ok, text}` を返す。`header_line` は読み取り時だけに使い、出力のヘッダーは常に1行目に書く。

行エラーが残っている場合や出力値の型が合わない場合は `{:error, {:row_errors, errors}}` を返す。`errors` は `{明細番号, エラー内容}` のリストで、ヘッダーを除く先頭の明細を1とする。成功行だけを書き出す場合は、呼び出し側で明示的に絞り込む。
