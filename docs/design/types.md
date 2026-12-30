# 型

[csv](csv.md) で宣言する型は、CSV 上の文字列と Elixir の値との対応を定める。

| 型 | Elixir 上の型 | CSV 上の値の例 |
| --- | --- | --- |
| `text` | `String.t()` | `コンビニ` |
| `integer` | `integer()` | `1200` |
| `date` | `Date.t()` | `2026/12/25` |

入力時に各カラムの文字列を宣言した型の値に変換する。[transformation](transformation.md) は変換後の値を扱う。出力時には出力側の型に従って値を文字列に変換する。

例えば、`integer` として定義した「利用金額」は整数として扱える。

```elixir
resolve "金額", column("利用金額") do
  amount -> abs(amount)
end
```

## 日付型

`date` の書式は文字列リテラルで指定する。年は4桁、月と日はゼロ埋めした2桁で扱う。

| 書式 | 入出力の例 |
| --- | --- |
| `yyyy-mm-dd` | `2026-01-02` |
| `yyyy/mm/dd`（既定） | `2026/01/02` |

この2種類以外の書式を列に指定するとコンパイル時に `ArgumentError` が発生する。読み込み時には `resolve` の実行前に各列を検証する。例えば `yyyy/mm/dd` の列に `2026-01-02`、`2026/1/2`、`2026/02/30` があると、書式の不一致または存在しない日付として `Csvtl.transform/3` が `ArgumentError` で停止する。

変換中は `Date` を受け渡す。[CSV の宣言](csv.md#日付の書式) で入出力の書式を別々に指定できるため、日付列の転記は `resolve "日付", column("利用日")` だけでよい。
