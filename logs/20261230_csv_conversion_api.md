# CSV の読み取りと変換 API の結果

## 2026-12-30 CSV 定義に沿って明細を読み取る案

家計簿の取り込み画面を題材に、[CSV 定義](../docs/design/csv.md) だけで入力を読み取れるようにする案を考える。

### どこで処理が重なったか

`Csvtl.transform/3` はヘッダーと宣言した列を対応付け、文字列を型のある値に変換してから `resolve` に渡す。戻り値は出力 CSV で、途中の入力値を参照できない。日付が1件でも不正だと例外で処理が止まる。

家計簿では、失敗した明細も入力表に残し、後続の明細を変換したい。そのため利用側のアプリが CSV を読み、列を選び、日付と金額を解釈してから `Csvtl.transform_row/2` に渡している。このままでは CSV 定義の読み方を変更するたびに、家計簿の読み取り処理も見直す必要がある。

**CSV 定義だけで判断できることは csvtl が引き受ける**のが自然に思える。たとえば「金額が整数として読めない」は csvtl が返せる。「金額が 0 円なら要確認と表示する」は家計簿が決める。

### 入力と戻り値の例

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

### CSV 定義をどう渡すか

現状の `Card.statement()` が返すのは列のリストだけで、ヘッダー位置は `Card.statement(:header_line)` に分かれている。上の呼び方だけでは、5行目にヘッダーがある定義を正しく読めない。

| 案 | 呼び出し | 検討点 |
| --- | --- | --- |
| 定義全体を返す関数節を追加 | `Csvtl.parse(csv, Card.statement(:definition))` | 既存の列リストを使うコードを保てる。変換定義の生成時にも同じ定義を参照できる |
| 引数なしで定義全体を返す | `Csvtl.parse(csv, Card.statement())` | 普段の呼び方は短い。列リストを直接使う箇所の変更が必要 |
| 変換定義から入力情報を取る | `Csvtl.parse(csv, Card.normalize())` | 現在の `from` と `header_line` を使える。入力確認だけでも変換定義が要る |

#### 定義をデータとして扱う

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

### 家計簿に取り込むまで

1. csvtl で上の3件、列順の入れ替え、必須列不足、ヘッダー位置の上書きをテストにする。入力の失敗と 変換規則の失敗 を別々に確認できるようにする。
2. 家計簿が現在受け付ける日付2書式の混在と、引用符で囲んだ `"1,200"` をどう宣言するか検討する。日付を1書式に限定する案では混在ファイルの結果が変わる。[列の制約](20261230_column_constraints.md) と同様、どこまで入力定義に明示するかを決める。
3. csvtl に読み取り機能が入ったら利用側で csvtl のバージョンを更新する。同じ CSV で入力表示、期間、除外件数、出力内容を比較してから重複するパース処理を外す。成功値を `transform_row/2` に渡し、ラベル、絞り込み、変換結果の表示順での全件コピーは家計簿に残す。

## 2026-12-30 加工関数の Result と `return`

`resolve` の加工ブロックは原則として Result を返す案。csvtl が提供する `format_date(date, "yyyy/mm/dd")` は、日付を指定書式の文字列にして Result で返す。指定できる書式は `date` 宣言と同じ2種類とする。日付を `text` 型の摘要に埋めるなど、変換規則の中で日付の文字列が必要なときに使う。`date` 型の列同士の転記は、列の書式宣言だけで書ける。

加工ブロックで `String.trim/1` のような関数から通常の値を受け取ったときは、`return value` と括弧なしで書いて成功結果を明示する。`return` は1引数の関数とする。

```elixir
resolve "摘要", column("利用店名・商品名") do
  shop -> return String.trim(shop)
end
```

この `return value` はモナドの `return` と同じ役割で、値を成功結果に包む。呼んだ位置で関数を途中終了する動作は持たない。`format_date` が返す Result はそのまま加工ブロックの結果にする。そこに `return` を付けると Result 自体を成功値として包むことになる。

`return` は通常の値を返す箇所を見つけやすくする一方で、Elixir の最後の式が返る仕組みは残る。すべての加工ブロックで終端を明示したい場合は、成功値を包む `return` とは別に、Result をそのまま返す構文が必要かを考える。

既存の加工ブロックは通常の値を返せる。Result を必須にする範囲は加工ブロックを候補とし、既存の定義のために一時的に両方を受ける移行期間が必要かを確認する。ブロックのない `resolve "日付", column("利用日")` のような転記は、そのまま書ける形を候補にする。

## 2026-12-30 CSV データと変換 API の案

この案では、先の例で定義の直下に置いた `header_line` を `options` にまとめる。行全体の `raw` を保存する案から、失敗したセルごとに元の文字列を残す案に変わった。

### 公開 API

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

### パース成功時の CSV データ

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

### 行エラーの扱い

- 行のパースに失敗したら、列名をキーにして失敗した列だけをまとめる。`reason` に失敗の理由、`raw` にそのセルの型変換前の文字列を残す。
- `transform/2` は成功行に変換規則を適用し、失敗行は同じ位置に残す。
- `unparse/1` は行エラーが残っていれば書き出しを止め、`{:error, reason}` を返す。成功行だけを出力する場合は利用側で明示的に絞り込む。

## 2027-01-01 parse と transform の結果を3種類に分ける案

「成功・失敗・エラー」だと、失敗とエラーの区別が読み手に伝わりにくい。
入力がルールを満たすかどうかを表すなら「有効・無効・エラー」が候補になる。

| 結果 | 意味 | 例 |
| --- | --- | --- |
| 有効 | その段階のルールを満たし、値を返せた | 整数の列で `"42"` を `42` に変換 |
| 無効 | 入力がルールを満たさないと判断できた | 整数の列に `"abc"` が入っていた |
| エラー | 処理上の問題で判定や変換を完了できなかった | 変換に必要な対応表を読み込めなかった |

### Elixir で結果が3種類以上ある場合の命名

公式ドキュメントの例では、成功に `:ok` を使い、呼び出し側が個別に扱う状態に固有の名前を付けている。

- [DateTime.from_naive/3](https://hexdocs.pm/elixir/DateTime.html#from_naive/3) は `:ok`、`:ambiguous`、`:gap`、`:error` を区別する。
- [GenServer.start_link/3](https://hexdocs.pm/elixir/GenServer.html#start_link/3) は起動を見送る場合に `:ignore` を返す。
- [Plug.Conn.read_body/2](https://hexdocs.pm/plug/Plug.Conn.html#read_body/2) は読み残しがある場合に `{:more, partial_body, conn}` を返す。

入力不正も `:error` で表す例がある。[Date.from_iso8601/2](https://hexdocs.pm/elixir/Date.html#from_iso8601/2) は `{:error, :invalid_date}`、[Ecto.Changeset.apply_action/2](https://hexdocs.pm/ecto/Ecto.Changeset.html#apply_action/2) は無効な変更に `{:error, changeset}` を返す。

### CSVTL での候補

`:valid` と `:invalid` は有効・無効の対称性が分かりやすい。
一方、`parse` と `transform` はどちらも値を生成するため、処理の完了を表す `:ok` を第一候補とする。

```elixir
{:ok, value} | {:invalid, reason} | {:error, reason}
```

入力不正を `:invalid` として独立させるのは、呼び出し側で無効な行を個別に扱えるようにするための CSVTL 独自の設計案。
無効な行をスキップするか処理を止めるかは、結果の分類とは別に検討する。
