# CSV データと変換 API の案

## 公開 API

| 呼び出し | 入力 | 成功時の値 |
| --- | --- | --- |
| `Csvtl.parse(text, definition)` | CSV 文字列 | `{:ok, data}` |
| `Csvtl.transform(data, rule)` | CSV データ | `{:ok, converted_data}` |
| `Csvtl.transform(text, rule)` | CSV 文字列 | `{:ok, converted_text}` |
| `Csvtl.unparse(data)` | CSV データ | `{:ok, text}` |

`parse/2` は表を読み取れたら `{:ok, data}`、定義した列名がヘッダーにないなど、表を作れない場合は `{:error, reason}` を返す。個々の行にエラーがあっても、表を読み取れたら `{:ok, data}` になる。

`transform/2` も Result を返す。CSV データの変換では、個々の行の失敗を `converted_data.rows` に残す。変換全体が失敗した場合は `{:error, reason}` を返す。

文字列の変換では書き出しまで行うため、行エラーが残っていれば `{:error, reason}` を返す。

```elixir
with {:ok, data} <- Csvtl.parse(text, rule.from),
     {:ok, converted_data} <- Csvtl.transform(data, rule) do
  Csvtl.unparse(converted_data)
end
```

## パース成功時の CSV データ

`{:ok, data}` の `data` は次の形をとる。CSV 定義の `options` と `columns` に、 **行ごとの Result** を入力順に並べた `rows` を加える。

```elixir
%{
  options: [header_line: 5],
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

パース後は入力定義（`rule.from`）、変換後は出力定義（`rule.to`）の `options` と `columns` を持つ。列順と書式がデータに残るので、`unparse/1` に定義を渡し直す必要がない。

`header_line` は `parse/2` だけが解釈する。既定は1行目で、呼び出し時の上書きは設けない。`unparse/1` は先頭にヘッダーを書く。

## 行エラーの扱い

- 行のパースに失敗したら、列名をキーにして失敗した列だけをまとめる。`reason` に失敗の理由、`raw` にそのセルの型変換前の文字列を残す。
- `transform/2` は成功行に変換規則を適用し、失敗行は同じ位置に残す。
- `unparse/1` は行エラーが残っていれば書き出しを止め、`{:error, reason}` を返す。成功行だけを出力する場合は利用側で明示的に絞り込む。
