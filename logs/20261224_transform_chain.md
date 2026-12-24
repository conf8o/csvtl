# 変換をつなぐ方法と、中間行の扱い

[形式の宣言](20261224_source_declaration.md) と [行変換](20261224_row_transform.md) の試作を使い、カード明細を取引一覧に直してから、金額と摘要の2列だけを取り出す。

```text
rakuten  ── normalize ──▶  transaction  ── summarize ──▶  report
```

ここで選ぶのは、変換をつないで新しい変換を作るか、すでに読み込んだ行を順に渡すか。途中で金額が0の行を除外する場合に違いが出る。

## 変換を定義するときにつなぐ

```rhombus
def pipeline = then(normalize, summarize)
```

`then` は2つの変換を受け取り、前段の入力形式と後段の出力形式を持つ新しい変換を返す。中間の形式はこの時点で照合する。行の処理は実行時に `second.convert(first.convert(row))` の順で行う。

3段目に摘要を伏せる処理を加えると、左から順に読める。

```rhombus
transform anonymize(report as row) -> report:
  "label": "非公開"
  "amount": row["amount"]

def pipeline:
  normalize
    |> then(_, summarize)
    |> then(_, anonymize)
```

この連鎖で同じ入力を処理すると `[-1200, "非公開"]` になった。`|>` はRhombusの関数適用で、`then(_, summarize)` は前段を引数に取る関数になる。専用の連鎖演算子を増やさずに済む。[`|>` と `_` の使い方](https://docs.racket-lang.org/rhombus-guide/function-shorthand.html)

## 行を渡すときにつなぐ

1行を試すだけなら、両方の関数をそのまま呼べる。

```rhombus
input |> normalize.convert |> summarize.convert
```

形式の照合は省かれる。`input |> normalize` も試したが、今回の `normalize` は形式と関数を持つ値なので、直接呼ぶと関数でないというエラーになった。

複数行なら、行のリストを受け取って行のリストを返す関数を並べられる。絞り込みの位置が明示できる。

```rhombus
[input, zero]
  |> apply_rows(normalize)
  |> nonzero
  |> apply_rows(summarize)
```

`nonzero` は変換後の数値を比較する。元の `"利用金額"` は文字列なので、`normalize` より前に置くなら入力列の名前と比較方法を変える必要がある。

| 方法 | 形式の照合 | 行数 | 使いどころ |
| --- | --- | --- | --- |
| `then(a, b)` | 連鎖を定義するとき | 1行から1行 | 変換を名前付きで再利用 |
| `row |> a.convert |> b.convert` | 呼び出し側で確認 | 1行から1行 | 1件の中間結果を調べる |
| `rows |> apply_rows(a) |> nonzero |> apply_rows(b)` | 呼び出し側で確認 | 0件以上 | 絞り込みを含む処理を試す |

試作の `apply_rows` は段ごとにリストを作る。大きなCSVの処理では、1行を読み、変換して書く流れを保ちたい。絞り込みを追加するなら、`where(transaction, predicate)` のように入出力が同じ形式の処理を作り、1件を通すか落とすかを明示する案がある。この場合は `then` も0件の結果を後段に渡さずに扱えるようにする。

## どこまで一致すればつないでよいか

試作では `first.dst == second.src` を条件にした。形式の名前が違っても、文字コード、区切り文字、列名と列順が同じなら接続できた。列順だけ、文字コードだけ、区切り文字だけを変えた場合はそれぞれ `then` でエラーになった。

| 比較する対象 | 利点 | 注意点 |
| --- | --- | --- |
| CSV形式全体 | 中間CSVをそのまま渡すときの設定差を検出できる | メモリ上で処理するだけでも区切り文字の差で止まる |
| 列名の集合 | 名前で引く行なら並べ替えに強い | 同じ名前で値の型や意味が違っても通る |
| 列名と値の型 | 数値と文字列の不一致を接続前に検出できる | 同じ整数でも単位や符号の規約が違えば別途確認が要る |

具体的には `normalize` が返す `"amount"` は整数の `-1200`。後段で `parse_int(row["amount"])` と書くと形式の照合を通過し、行の評価で失敗した。中間CSVに書き出して読み戻す場合は、数値を文字列に変換してから再び読むため、同じ処理でも結果が変わり得る。

まずはメモリ上の連鎖で値をそのまま渡し、形式全体の一致を求める案で試したい。中間形式を使い回す際に設定差が問題になったら、行の列構成とCSVの読み書き設定を分けて扱う。型を導入するときは、入力CSVから読み取った値と変換後の値のどちらを指すかも決める必要がある。

## 実行の入口

ファイルを扱う場合の候補は `run(pipeline, "card.csv", "report.csv")`。変換の定義にファイル名を埋め込まず、実行時に指定する。`pipeline.src` で読み、`pipeline.convert` を各行に適用し、`pipeline.dst` の列順と設定で書く。中間ファイルを保存したい場合は、`run` を2回呼ぶ。ここは未実装の案。

## 試作 3/3

前の2件の試作に次のコードを続ける。ここでは `normalize` と `summarize` の2段を使う。最初の出力は合成した変換で1件を処理した結果。2番目は2件から金額0の行を除いた結果。最後は同じ0円の行を絞り込みなしで処理した結果。

```rhombus
source report:
  header: ["amount", "label"]

transform summarize(transaction as row) -> report:
  "label": row["description"]
  "amount": row["amount"]

fun then(first, second):
  if first.dst != second.src
  | error("incompatible formats")
  | Transform(first.src, second.dst,
              fun (row): second.convert(first.convert(row)))

def pipeline:
  normalize
    |> then(_, summarize)

println(ordered(pipeline, input))

fun apply_rows(t):
  fun (rows): rows.map(t.convert)

def zero = {"利用日": "2026/12/24",
            "利用店名・商品名": "手数料",
            "利用金額": "0"}


fun nonzero(rows):
  rows.filter(~keep: fun (row): row["amount"] != 0)

def result:
  [input, zero]
    |> apply_rows(normalize)
    |> nonzero
    |> apply_rows(summarize)

println(result)
println(ordered(pipeline, zero))
```

```text
[-1200, "書店"]
[{"amount": -1200, "label": "書店"}]
[0, "手数料"]
```

`[input, zero]` を `[zero]` に替えると、絞り込みの結果は `[]` になった。
