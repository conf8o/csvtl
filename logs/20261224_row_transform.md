# 行変換に名前を付け、入力列を参照する

[たたき台](20261224_tatakidai.md) の `transform rakuten -> transaction:` は、変換の向きと出力列の対応が読みやすい。処理を再利用する場面では、同じ2形式の間に複数の変換を置けるか、実行時にどれを選ぶかが問題になる。

## 処理を何で識別するか

たとえば、同じ取引の金額を支出として負にする処理と、原本の符号を保つ処理を用意する。

| 定義 | 呼び出す側 | 比較 |
| --- | --- | --- |
| `transform rakuten -> transaction:` | `lookup(rakuten, transaction)` | 形式の組で一意なら簡潔。複数の候補には選択規則が要る |
| `transform normalize(rakuten as row) -> transaction:` | `normalize.convert(input)` | 名前で選べる。入力行を表す変数の範囲が明示される |
| `fun normalize_row(row):` と `def normalize = Transform(...)` | `normalize_row(input)` | 普通の関数として単体で試せる。形式の指定と列の対応が離れる |

名前付きの試作では、同じ `rakuten` → `transaction` に2つの定義を置き、同じ入力から `-1200` と `1200` をそれぞれ得られた。名前は通常のRhombusの束縛なので、別のモジュールから使うときも定義を選んで渡せる。

試作の `transform` と同じ行変換を通常の関数で書くと次の形になる。

```rhombus
fun normalize_row(row):
  {"amount": -parse_int(row["利用金額"]),
   "description": row["利用店名・商品名"],
   "date": parse_date(row["利用日"], "yyyy/MM/dd"),
   "account": "楽天カード"}

def normalize = Transform(rakuten, transaction, normalize_row)
```

この形では `Transform` が出力列の対応を知るには、`normalize_row` を呼び出す必要がある。宣言をマクロにする利点は、左辺の列名を先に取り出し、入力が0件でも変換先と照合できることにある。

## 列の参照を短くする

同じ列に対する3案を比べた。

| 記法 | 読み方 | 制約 |
| --- | --- | --- |
| `"description": row["利用店名・商品名"]` | 入力行の値を式で取り出す | `row[key]` のような動的な参照も書ける |
| `"description": col("利用店名・商品名")` | 現在の入力列を指定する | `col` がどの行を参照するかを束縛する仕組みが要る |
| `"description" <- "利用店名・商品名"` | 右の列を左の列へそのまま写す | コピー専用の構文が増え、`->` と矢印の向きが逆になる |

`<-` と `:` を混在させる試作でも同じ行を得られた。左辺を出力列に統一したまま、右辺の文字列が入力列名か定数かを区別できる。

```rhombus
transform normalize(rakuten as row) -> transaction:
  "amount": -parse_int(row["利用金額"])
  "description" <- "利用店名・商品名"
  "date": parse_date(row["利用日"], "yyyy/MM/dd")
  "account": "楽天カード"
```

この例で短くなるのは1行だけ。列のコピーが大半を占める変換で、`<-` が読みやすいか再評価したい。`"account": "楽天カード"` のような定数があるので、右辺の文字列を一律に入力列名と解釈する案は避けたい。

### `col` を残す場合

マクロの展開結果に `fun col(key): row[key]` を足すだけでは、利用者が書いた `col("利用日")` は未束縛になった。Rhombusのマクロが導入する名前と、利用者が書く名前には異なるスコープがある。

次の2案はどちらも動いた。

- `Syntax.make_id("col", src)` で利用側の文脈を持つ名前を作り、行ごとの関数として束縛する。`col("利用" ++ "日")` や関数を引数に渡す書き方も通る。周囲の同名の束縛を隠す可能性がある。
- `col` を式マクロとし、`syntax_parameter.relet` で展開中の行を指定する。次の例では変換の外での使用と、文字列リテラル以外の引数を展開時に拒否できた。

```rhombus
syntax_parameter.bridge current_row:
  #false

expr.macro 'col($(key :: String))':
  let row_id = syntax_parameter_meta.lookup('current_row')
  if row_id
  | '$row_id[$key]'
  | syntax_meta.error("col outside transform", key)

defn.macro 'transform $name $src -> $dst:
               $(key :: String): $expr ...
               ...':
  '«def $name:
     fun convert(row):
       syntax_parameter.relet current_row: 'row'
       {$key: $expr ..., ...}
     make_transform($src, $dst, [$key, ...], convert)»'

transform normalize rakuten -> transaction:
  "date": parse_date(col("利用日"), "yyyy/MM/dd")
  "description": col("利用店名・商品名")
  "amount": -parse_int(col("利用金額"))
  "account": "楽天カード"
```

`col("利用額")` のような誤記は、この式マクロでも行を評価した時点で初めて検出された。入力列の存在まで展開時に検査するなら、`source` の列名を展開時にも参照できる設計が要る。

現時点では `as row` を第一候補にする。入力行の名前を宣言で選べ、列参照を含む式をそのまま普通の関数に切り出せる。列名を静的に検査する要件が強くなったら、リテラルに限定した `col` を再検討する。

## 1行の評価と検査

左辺は出力列名。右辺は入力行を受け取るRhombusの式またはブロックとする。各列は同じ入力行を参照し、結果を名前で引けるマップにまとめる。出力の並びは `dst.columns` に従う。

複数行の処理も1列の中に閉じ込められた。ここで定義した `name` を別の列から参照すると未束縛になる。

```rhombus
  "description":
    def name = row["利用店名・商品名"]
    if name == ""
    | "不明"
    | name
```

複数の列で同じ計算を使う場合は、行を引数に取る関数に切り出せる。1行につき1回だけ計算したい場合は、行ごとの共通の束縛を検討する。列を並べ替えても結果が変わらないよう、右辺は副作用のない式を想定する。

| 検査する時点 | 試作で確認したこと |
| --- | --- |
| マクロ展開 | 左辺を `account` と書くと文字列リテラルを要求するエラー |
| 変換の作成 | 出力列の重複、過不足を拒否。列の記述順を入れ替えても同じ出力 |
| 行の評価 | 存在しない入力列はマップの参照でエラー。金額が `"不明"` なら整数変換でエラー |

入力が空なら誤った列参照は実行されない。実ファイルのヘッダーと `source` の照合、変換式が参照する列の検査は別々に必要になる。実行時のエラーには変換名、入力レコード番号、出力列名を添えたい。

## 試作 2/3

[形式の宣言](20261224_source_declaration.md) の試作に続けて実行する。上の比較例は同じ変換を定義する別案。この試作では `as row` を使った。日付は素通しで、数値変換と列順を確認する。

```rhombus
fun parse_int(s): String.to_int(s)
// 日付変換は試作の範囲外。入力文字列をそのまま返す。
fun parse_date(s, fmt): s

def input = {"利用日": "2026/12/24",
             "利用店名・商品名": "書店",
             "利用金額": "1200"}

class Transform(src, dst, convert)

fun ordered(t, row):
  def result = t.convert(row)
  for List (key: t.dst.columns):
    result[key]

fun make_transform(src, dst, keys, convert):
  if keys.length() != Set(& keys).length()
  | error("duplicate mapping")
  | if Set(& keys) != Set(& dst.columns)
    | error("output keys differ from header")
    | Transform(src, dst, convert)

defn.macro 'transform $(name :: Identifier)($(src :: Identifier) as $(row :: Identifier)) -> $(dst :: Identifier):
               $(key :: String) $(body && ': $_; ...')
               ...':
  'def $name = make_transform($src, $dst, [$key, ...],
                              fun ($row): {$key: block $body, ...})'

transform normalize(rakuten as row) -> transaction:
  "amount": -parse_int(row["利用金額"])
  "description": row["利用店名・商品名"]
  "date": parse_date(row["利用日"], "yyyy/MM/dd")
  "account": "楽天カード"

println(ordered(normalize, input))
```

結果は `["2026/12/24", "書店", -1200, "楽天カード"]`。続きは [変換の連鎖](20261224_transform_chain.md)。

- [Rhombus Guide — Expression Macros](https://docs.racket-lang.org/rhombus-guide/expr-macro.html)
- [Rhombus Metaprogramming — Syntax Parameters](https://docs.racket-lang.org/rhombus-meta/ref-syntax-parameter.html)
