# **CSV変換DSL 設計メモ**

## **1. 背景・目的**

家計簿アプリの基盤として、クレジットカードや銀行など、各サービスが提供するCSVを共通形式に変換するためのDSLを開発する。

家計簿固有のドメイン知識には依存せず、任意のCSV形式から別のCSV形式への変換を記述できる汎用的なDSLとする。

## **2. 基本方針**

- Rhombusを使用する。
- マクロによる内部DSL（Embedded DSL）として実装する。
- 宣言的で簡潔な構文を目指す。
- 独自のパーサーや評価器の実装は極力避け、Rhombusの既存機能を活用する。
- 宣言名は識別子、CSVの列名は文字列リテラルとして扱う。
- 日本語を含むCSVの列名をそのまま記述できるようにする。

## **3. 基本的なキーワード**

| キーワード       | 役割              |
| ----------- | --------------- |
| `header`    | CSVのヘッダー・列構造の宣言 |
| `source`    | CSVフォーマットの宣言    |
| `transform` | ソース間の変換の宣言      |
| `encoding`  | 文字コードの指定        |
| `delimiter` | 区切り文字の指定        |
| `->`        | 変換元と変換先の関係の表現   |
| `col`       | 変換元の列の参照        |

`col` は予約語ではなく、関数またはマクロとして実装することも考えられる。

## **4. 構文案**

### **header**

CSVのヘッダーを宣言する。

```rhombus
header rakuten_header:
  "利用日"
  "利用店名・商品名"
  "利用金額"

header transaction_header:
  "date"
  "description"
  "amount"
  "account"
```

- CSV上の列名をそのまま記述する。
- 列名は文字列リテラルとする。
- 宣言順を列の順序として扱う。

### **source**

CSVのフォーマットを宣言する。

```rhombus
source rakuten:
  encoding: "CP932"
  delimiter: ","
  header: rakuten_header

source transaction:
  encoding: "UTF-8"
  delimiter: ","
  header: transaction_header
```

- 特定のCSVファイルではなく、CSVの形式を表現する。
- 入力と出力を区別せず、同じ `source` として扱う。
- `header` によってヘッダー定義を参照する。

### **transform**

ソース間の変換を宣言する。

```rhombus
transform rakuten -> transaction:
  "date": parse_date(col("利用日"), "yyyy/MM/dd")
  "description": col("利用店名・商品名")
  "amount": -parse_int(col("利用金額"))
  "account": "楽天カード"
```

- 左辺に変換先の列名を指定する。
- 右辺に値を生成する式を記述する。
- `col` によって変換元の列を参照する。
- 右辺の式にはRhombusの関数や演算子を利用する。
- マッピングの記述順には意味を持たせず、出力順序は変換先のヘッダー定義に従う。

## **5. 全体の構文例**

```rhombus
#lang rhombus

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
  encoding: "UTF-8"
  header: transaction_header

transform rakuten -> transaction:
  "date": parse_date(col("利用日"), "yyyy/MM/dd")
  "description": col("利用店名・商品名")
  "amount": -parse_int(col("利用金額"))
  "account": "楽天カード"
```

## **6. 実装上の方向性**

- `header`、`source`、`transform` は `defn.macro` を利用した構文拡張を検討する。
- 各宣言は通常のRhombusのデータ構造や関数に展開する。
- 変換式の評価はRhombusの既存機能に委ねる。
- CSVの読み書きやデータ変換は通常の関数として実装する。
- 開発タスクの管理には `just` の利用を検討する。
- Rhombusの実行ファイルの環境依存パスを避けるため、`racket -y` や `raco` の利用も検討する。

## **7. 今後の検討事項**

- 宣言間の名前解決
- 変換元の行にアクセスする仕組み
- 変換定義の静的検証
- 列の型や制約の表現
- 行のフィルタリング
- 欠損値や変換エラーの扱い
- 変換の実行方法
- 複数の変換定義の管理

## **8. 参考資料**

Rhombus公式ドキュメント：

- [Definition and Declaration Macros](https://docs.racket-lang.org/rhombus-guide/defn-macro.html?utm_source=chatgpt.com)
- [Expression Macros](https://docs.racket-lang.org/rhombus-guide/expr-macro.html?utm_source=chatgpt.com)
- [Shrubbery Notation](https://docs.racket-lang.org/shrubbery/?utm_source=chatgpt.com)
- [Running Rhombus Programs](https://docs.racket-lang.org/rhombus-guide/running-cmdline.html?utm_source=chatgpt.com)

ここで示したキーワードや構文はあくまで設計のたたき台であり、動作検証は行っていない。Rhombusのマクロ機構との相性や実装の複雑さを確認しながら、必要に応じて変更すること。
