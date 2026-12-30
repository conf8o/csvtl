# CSV 定義に沿って明細を読み取る責務

家計簿の 取り込み画面 を題材に、[CSV 定義](../docs/design/csv.md) だけで入力を読み取れるようにする案を考える。

## どこで処理が重なったか

`Csvtl.transform/3` はヘッダーと宣言した列を対応付け、文字列を型のある値に変換してから `resolve` に渡す。戻り値は出力 CSV で、途中の入力値を参照できない。日付が1件でも不正だと例外で処理が止まる。

家計簿では、失敗した明細も入力表に残し、後続の明細を変換したい。そのため 利用側のアプリ が CSV を読み、列を選び、日付と金額を解釈してから `Csvtl.transform_row/2` に渡している。このままでは CSV 定義の読み方を変更するたびに、家計簿の読み取り処理も見直す必要がある。

**CSV 定義だけで判断できることは csvtl が引き受ける**のが自然に思える。たとえば「金額が整数として読めない」は csvtl が返せる。「金額が 0 円なら要確認と表示する」は家計簿が決める。

## 入力と戻り値の例

まず出力先も変換規則も指定せずに、入力を読めるとどうか。例では `Card.statement` に `date "利用日", format: "yyyy-mm-dd"` と `integer "利用金額"` を宣言する。

```elixir
csv = """
利用金額,利用日
1200,2026-01-02
300,2026-02-30
0,2026-01-04
"""

Csvtl.parse(csv, Card.statement())
```

```elixir
{:ok, [
  %{raw: ["1200", "2026-01-02"],
    result: {:ok, %{"利用日" => ~D[2026-01-02], "利用金額" => 1200}}},
  %{raw: ["300", "2026-02-30"],
    result: {:error, [%{column: "利用日", reason: :invalid_date}]}},
  %{raw: ["0", "2026-01-04"],
    result: {:ok, %{"利用日" => ~D[2026-01-04], "利用金額" => 0}}}
]}
```

- 入力順に1明細につき1件を返す。成功と失敗を別のリストに分けると、入力プレビューのために並べ直す必要がある。
- `raw` は CSV の引用符を解釈した後、型に変換する前のフィールドをファイルの列順で残す。列数が違う行もそのまま確認できる。画面で定義順に並べるにはヘッダーも必要なので、外側を `{:ok, %{headers: headers, rows: rows}}` にする案もある。家計簿からヘッダーの再解析をなくすならこちらがよさそう。
- 必須列がない、必須列名が重複して対応が決まらない、引用符が閉じず明細の境界が確定できない場合はファイル全体の `{:error, reason}` を返す。列数違いや型の不一致はその明細だけの失敗にする。
- 1行内の複数の不正値をすべて返すか。金額だけが不正な行の利用日も入力側の期間集計に使うなら、読み取れた列の値も残したい。

## CSV 定義をどう渡すか

現状の `Card.statement()` が返すのは列のリストだけで、ヘッダー位置は `Card.statement(:header_line)` に分かれている。上の呼び方だけでは、5行目にヘッダーがある定義を正しく読めない。

| 案 | 呼び出し | 検討点 |
| --- | --- | --- |
| 定義全体を返す関数節を追加 | `Csvtl.parse(csv, Card.statement(:definition))` | 既存の列リストを使うコードを保てる。変換定義の生成時にも同じ定義を参照できる |
| 引数なしで定義全体を返す | `Csvtl.parse(csv, Card.statement())` | 普段の呼び方は短い。列リストを直接使う箇所の変更が必要 |
| 変換定義から入力情報を取る | `Csvtl.parse(csv, Card.normalize())` | 現在の `from` と `header_line` を使える。入力確認だけでも変換定義が要る |

### 定義をデータとして扱う

引数なしの関数が定義全体を返す案を第一候補にする。`csv card do ... end` から生成される `card/0` は、その CSV の読み書きに必要な情報を1つの値にまとめて返す。列は宣言順を保つためにリストにする。

```elixir
defmodule Statements do
  import Csvtl

  csv card do
    date "利用日", format: "yyyy-mm-dd"
    text "利用店名・商品名"
    integer "利用金額"
  end
end

definition = Statements.card()
# %{
#   header_line: 1,
#   columns: [
#     %{name: "利用日", type: :date, rules: [format: "yyyy-mm-dd"]},
#     %{name: "利用店名・商品名", type: :text, rules: []},
#     %{name: "利用金額", type: :integer, rules: []}
#   ]
# }

Csvtl.parse(csv, definition)
Enum.map(definition.columns, & &1.name)
```

日付の書式や整数の範囲も各列の `rules` に持たせられる。変換定義の `from` と `to` にも同じ形の値を持たせれば、`Csvtl.parse(csv, rule.from)` と単独のパースで読み方が揃う。ヘッダー位置は `rule.from.header_line` に集約できる。

戻り値を変える場合は、列リストを直接使う箇所を洗い出す。ヘッダー位置の上書きと、既存の `transform/3` が失敗時に例外を出す振る舞いもテストで確認する。

## 書式と制約をどう書くか

[現在の CSV 定義](../docs/design/csv.md) では、ファイル内のヘッダー位置を `options do` に書き、日付の書式を列に直接書く。列の宣言と、生成されたデータを読むときの名前を分けて考える。

```elixir
csv ratings do
  options do
    header_line 5
  end

  date "回答日", format: "yyyy-mm-dd"
  integer "評価", min: 1, max: 5
end
```

`min:` と `max:` は[列の制約の案](20261230_column_constraints.md)。宣言に `rules: [min: 1, max: 5]` と書く方法もあるが、列名のすぐ隣に範囲が見える上の書き方を第一候補にしたい。

生成したデータでは `column.rules` と呼ぶ案がある。`options` は宣言時に省略できる項目を表しやすい。一方、書式を省略しても日付には既定の `yyyy/mm/dd` が適用される。読み手が「この列は何を受け付けるか」を調べるなら、既定値を含めた規則を返す方が分かりやすい。

```elixir
# date "回答日" の場合
%{name: "回答日", type: :date, rules: [format: "yyyy/mm/dd"]}
```

もう一案は `%{name: "回答日", type: :date, format: "yyyy/mm/dd", constraints: []}`。書式は文字列と値の対応を決め、範囲は値の妥当性を決める。たとえば出力時、日付の書式は文字列を作るために使い、評価の範囲は書き出す前の検証に使う。この違いを構造にも出すか、読み書きと検証をまとめて `rules` と呼ぶかが論点になる。

### 方針案：列に直接書き、生成データでは `rules` にまとめる

DSL では `format:`、`min:`、`max:` を列名の後に直接書く。`rules:` の指定は不要とする。上の `ratings` の例からは次の値を生成する。

```elixir
%{
  header_line: 5,
  columns: [
    %{name: "回答日", type: :date, rules: [format: "yyyy-mm-dd"]},
    %{name: "評価", type: :integer, rules: [min: 1, max: 5]}
  ]
}
```

全列が `name`、`type`、`rules` を持つ。既定値を含めて適用する規則がない列では `rules: []` とする。これなら、列を読み取る側は型ごとに規則のキーを拾い集めずに、`Types.parse(column.type, value, column.rules)` のように型ごとの処理へ渡せる。

## 家計簿に取り込むまで

1. csvtl で上の3件、列順の入れ替え、必須列不足、ヘッダー位置の上書きをテストにする。入力の失敗と [変換規則の失敗](20261230_csvtl_results_and_date_formats.md) を別々に確認できるようにする。
2. 家計簿が現在受け付ける日付2書式の混在と、引用符で囲んだ `"1,200"` をどう宣言するか検討する。日付を1書式に限定する案では混在ファイルの結果が変わる。[列の制約](20261230_column_constraints.md) と同様、どこまで入力定義に明示するかを決める。
3. csvtl に読み取り機能が入ったら 利用側で csvtl のバージョンを更新する。同じ CSV で入力表示、期間、除外件数、出力内容を比較してから重複するパース処理を外す。成功値を `transform_row/2` に渡し、ラベル、絞り込み、変換結果の表示順での全件コピーは家計簿に残す。
