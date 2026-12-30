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

この定義を [Csvtl.parse/2](api.md#parse2) に渡すと5行目から読み始める。変換定義で `from saison` を指定した場合も同じ位置から読む。呼び出し時の上書きは設けない。出力側のヘッダーは常に1行目に書き出す。

指定行から末尾までを CSV として解析する。前置きでは引用符内の改行も数えるため、注記1件が2行にまたがり、その直後に列名がある場合は `header_line 3` を指定する。行番号が範囲外の場合や、指定行に入力定義で宣言した列名がない場合は `{:error, reason}` を返す。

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

[Csvtl.parse/2](api.md#parse2) は指定行から UTF-8 の CSV を読み取り、ヘッダー先頭の BOM を取り除く。宣言した列の不足や重複、文字コードの不正、CSV の構文エラーは表全体のエラーとして返す。
