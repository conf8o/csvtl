# 型

[csv](csv.md) で宣言する型は、CSV 上の文字列と Elixir の値との対応を定める。

| 型 | Elixir 上の型 | CSV 上の値の例 |
| --- | --- | --- |
| `text` | `String.t()` | `コンビニ` |
| `integer` | `integer()` | `1200` |
| `date` | `Date.t()` | `2026-12-25` |

入力時に各カラムの文字列を宣言した型の値に変換する。[transformation](transformation.md) は変換後の値を扱う。出力時には出力側の型に従って値を文字列に変換する。

例えば、`integer` として定義した「利用金額」は整数として扱える。

```elixir
resolve "金額", column("利用金額") do
  amount -> abs(amount)
end
```
