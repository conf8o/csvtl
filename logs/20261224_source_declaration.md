# CSV形式の宣言をどこまで短くできるか

[たたき台](20261224_tatakidai.md) の `header` と `source` を、同じ列構成を複数のファイルで使う場合と、1回だけ使う場合で比べた。ここでは `source` を入力にも出力にも使えるCSV形式の値とする。

## 列の並びに名前を付ける条件

`header` には出力順に列名を並べる。入力ではこの順で列を照合する案とする。たとえば、同じ取引一覧をUTF-8とCP932の2種類で出すなら、列順を一箇所で管理できる。

```rhombus
source transaction:
  header: transaction_header

source transaction_cp932:
  header: transaction_header
  encoding: "CP932"
```

出力が1種類なら、列名のリストをそのまま渡せる。たたき台の2つの形式をこの形で書くと、宣言が2つで済む。

```rhombus
source rakuten:
  encoding: "CP932"
  header: ["利用日", "利用店名・商品名", "利用金額"]

source transaction:
  header: ["date", "description", "amount", "account"]
```

| 書き方 | 向いている場面 | 気になる点 |
| --- | --- | --- |
| `header` を独立させる | 列の共有、列数が多いCSVの差分確認 | 参照が一度だけでも名前が増える |
| `header: [...]` | 短い列構成をその場で読む | 列が増えると横に長くなる |
| `header:` の下に1列ずつ書く | 長い列構成を1つの形式で使う | 参照と列挙の両方を扱う構文が要る |
| Rhombusの関数呼び出し | 形式を別の関数から組み立てる | キーワード引数の `~` が増える |

関数だけでも同じ値を作れる。短い入力ならこの形も読みやすい。

```rhombus
def rakuten = make_source(~header: ["利用日", "利用店名・商品名", "利用金額"],
                          ~encoding: "CP932")
def transaction = make_source(~header: ["date", "description", "amount", "account"])
```

まずは 独立した `header` 宣言を省略可能にし、`source` の `header:` にはリストを返す式を渡す案がよさそう。列名の共有とインライン指定で同じ検査を使える。長い列構成はリストを複数行に分けても書ける。

## 設定順と既定値

たたき台の構文例には `delimiter` の省略がある。固定順のマクロパターンで試すと、省略時にも `encoding` と `delimiter` を入れ替えたときにも展開に失敗した。

試作では各設定をRhombusのキーワード引数に変換し、`header` を必須、`encoding` を `"UTF-8"`、`delimiter` を `","` とした。設定の順序は自由。文字コードの自動判定は保留し、ここでは明示された設定か既定値を使う。

| 試した変更 | 結果 |
| --- | --- |
| `header` と `encoding` の順序を交換 | 同じ形式が得られた |
| `header` を2回書く | キーワードの重複で展開時にエラー |
| `header` を省く | 必須のキーワード引数が足りずエラー |
| `header: [1, 2, 3]` | 形式を作るときに `List.of(String)` の検査でエラー |
| 同じ列名を2回書く | 形式を作るときにエラー |

重複列を許すと、同じ名前からどちらの値を取り出すか決まらない。列名をキーにした行を扱う間は重複を拒否したい。空の列名や空のリスト、区切り文字の長さと対応文字コードは別途検討する。

## 宣言間の名前解決

`header` と `source` はそれぞれ通常の `def` に展開する。試作では未定義のヘッダー、ヘッダー宣言より前の参照、同じ名前の `source` の再定義でエラーになった。宣言順を `header` → `source` → `transform` とすれば、名前の登録表を用意せずにRhombusの束縛を使える。

列名は文字列のままなので、`"利用店名・商品名"` のような表記を識別子に変換する必要もない。

## 試作 1/3

Racket 9.3、Rhombus 1.1 で確認した。次のコードに [行変換](20261224_row_transform.md) と [連鎖](20261224_transform_chain.md) の試作を順に続けて1つの `.rhm` に保存し、`mise exec -- racket -y ファイル名.rhm` で実行できる。入力はメモリ上の行で、文字コードと区切り文字は設定値として保持する。

```rhombus
#lang rhombus
import:
  rhombus/meta open

defn.macro 'header $(name :: Identifier):
               $(key :: String)
               ...':
  'def $name = [$key, ...]'

class Format(encoding, delimiter, columns)
fun make_source(~header: columns :: List.of(String),
                ~encoding: enc :: String = "UTF-8",
                ~delimiter: sep :: String = ","):
  if columns.length() != Set(& columns).length()
  | error("duplicate header")
  | Format(enc, sep, columns)

defn.macro 'source $(name :: Identifier):
               $option
               ...':
  let [arg, ...] = [as_keyword(option), ...]
  'def $name = make_source($arg, ...)'

meta:
  fun as_keyword(stx):
    match stx
    | 'encoding: $value': '~encoding: $value'
    | 'delimiter: $value': '~delimiter: $value'
    | 'header: $value': '~header: $value'
    | ~else: syntax_meta.error("invalid source option", stx)

header rakuten_header:
  "利用日"
  "利用店名・商品名"
  "利用金額"

header transaction_header:
  "date"
  "description"
  "amount"
  "account"

source rakuten:
  encoding: "CP932"
  header: rakuten_header

source transaction:
  header: transaction_header
```

- [Rhombus Guide — Definition and Declaration Macros](https://docs.racket-lang.org/rhombus-guide/defn-macro.html)
- [Rhombus Reference — Function Calls](https://docs.racket-lang.org/rhombus-reference/ref-function-call.html)
