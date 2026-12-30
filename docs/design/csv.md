# csv — CSV の構造定義

`csv` は CSV のカラム構造に名前を付ける。各行に[型](types.md)とカラム名を書く。

```elixir
csv rakuten do
  date "利用日"
  text "利用店名・商品名"
  integer "利用金額"
end

csv transaction do
  date "利用日"
  text "店名"
  text "ジャンル"
  integer "金額"
  text "取引区分"
  text "摘要"
end
```

CSV の構造は変換処理から独立して定義する。同じ CSV 定義を [transformation](transformation.md) の入力側にも出力側にも使える。

出力 CSV のカラム順は、出力側の CSV 定義で宣言した順序で決まる。

## 日付の書式

`date` の `format:` で、入力列が受け付ける書式と出力列に書き出す書式をそれぞれ指定できる。次の例では `2026/01/02` を読み、`2026-01-02` と書き出す。

```elixir
csv statement do
  date "利用日", format: "yyyy/mm/dd"
end

csv entries do
  date "日付", format: "yyyy-mm-dd"
end

transformation normalize do
  from statement
  to entries

  resolve "日付", column("利用日")
end
```

書式を省略すると、入力・出力ともに `yyyy/mm/dd` になる。従来のハイフン区切りを使う列には `format: "yyyy-mm-dd"` を指定する。入力の検証とエラーについては [日付型](types.md#日付型) を参照。

## 入力ファイル内のヘッダー位置

入力形式ごとに、列名がある行を `options` ブロック内の `header_line` で指定できる。行番号は1から始まり、空行も数える。`options` を省略すると1行目になる。指定する場合は `csv` の先頭に1つだけ書く。カラム定義の後に置くとコンパイル時にエラーになる。

```elixir
csv saison do
  options do
    header_line 5
  end

  text "利用日"
  text "ご利用店名及び商品名"
  integer "利用金額"
end
```

[変換定義](transformation.md) で `from saison` を指定すると、`Csvtl.transform(csv, Card.normalize())` は5行目から読み始める。ファイルごとに位置が異なる場合は `Csvtl.transform(csv, Card.normalize(), header_line: 3)` のように上書きできる。出力側のヘッダーは常に1行目に書き出す。

指定行から末尾までを CSV として解析する。前置きでは引用符内の改行も数えるため、注記1件が2行にまたがり、その直後に列名がある場合は `header_line: 3` を指定する。行番号が範囲外の場合や、指定行に入力定義で必要な列名がない場合は `ArgumentError` が発生する。

## 定義をデータとして取得する

`csv` と同名の引数なしの関数は、CSV 全体の設定と宣言順の列をまとめたマップを返す。

```elixir
csv ratings do
  date "回答日"
  integer "評価", min: 1, max: 5
  text "備考"
end

# ratings() の戻り値
%{
  options: [],
  columns: [
    %{name: "回答日", type: :date, rules: []},
    %{name: "評価", type: :integer, rules: [min: 1, max: 5]},
    %{name: "備考", type: :text, rules: []}
  ]
}
```

宣言では `format:`、`min:`、`max:` を列名の後に書く。`options` と各列の `rules` は明示した値だけを保持する。例えば `header_line 1` を書くと `options: [header_line: 1]` になり、省略すると `options: []` になる。読み書きするときに、ヘッダー位置は 1、日付書式は `yyyy/mm/dd` を既定値として補う。[変換定義](transformation.md) の `from` と `to` にも同じ構造のマップが入る。

以前の列タプルのリストを参照するコードは、例えば列名の取得を `Enum.map(ratings().columns, & &1.name)` に変更する。変換定義で明示された入力ヘッダー位置は `rule.from.options[:header_line]` で参照できる。省略時は `nil` になる。

## CSV の読み取り

`Csvtl.parse/2` は変換定義なしで UTF-8 の CSV を読み取る。先頭の BOM は取り除く。`Csvtl.parse(csv, ratings(), header_line: 3)` のようにヘッダー位置を上書きできる。

```elixir
Csvtl.parse("評価,回答日,備考\n5,2026/01/02,良い\n0,2026/01/03,未回答", ratings())
# {:ok, %{
#   headers: ["評価", "回答日", "備考"],
#   rows: [
#     %{raw: ["5", "2026/01/02", "良い"],
#       result: {:ok, %{"評価" => 5, "回答日" => ~D[2026-01-02], "備考" => "良い"}}},
#     %{raw: ["0", "2026/01/03", "未回答"],
#       result: {:error, [%{column: "評価", reason: :below_min}]}}
#   ]
# }}
```

`headers` と `raw` は未宣言の列も含めてファイルの列順を保つ。`raw` は CSV の引用符を解釈した後の文字列で、成功した行のマップには宣言した列だけが入る。

- 列数がヘッダーと異なる明細は `:column_count` と期待数・実数を返す。列数が合う場合は全列を検証し、失敗を宣言順に並べる。理由は `:invalid_format`、`:invalid_date`、`:invalid_integer`、`:below_min`、`:above_max` のいずれか。後続行の読み取りは続ける。
- ファイル単位の失敗は `{:error, reason}` で返す。理由は `:missing_header`、`{:missing_columns, names}`、`{:duplicate_columns, names}`、`:invalid_encoding`、`:invalid_csv`。列名の不足・重複は宣言した列について調べる。
- `Csvtl.transform/3` は同じ読み取り処理を使い、ファイルまたは明細の読み取りに失敗すると `ArgumentError` で停止する。
