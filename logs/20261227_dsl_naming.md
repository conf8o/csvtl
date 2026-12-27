# 命名の議論 — 列の定義、変換規則、実行

## 背景

csvtl では、ある CSV から列を選び、値を加工して、扱いやすい別の CSV を作る。
`convert` は信号やファイル形式の変換を連想させる。同じ処理を宣言時に
`transform`、実行時に `convert` と呼ぶと、両者の違いが分かりにくい。

[PR #4](https://github.com/conf8o/csvtl/pull/4) では、`transform` で規則を宣言し、
アプリケーションが `Csvtl.run(csv, Card.rakuten_normalize())` で実行する形にした。
引数なしの関数も括弧付きで呼び、戻り値の変換規則を渡す。

## 比較した候補

| 列の定義 | 変換規則 | 実行 | 読み方・気になる点 |
| --- | --- | --- | --- |
| `header` | `transform` | `run` | PR #4 の案。CSV のヘッダーから列の型まで想像できるか。 |
| `schema` | `transform` | `run` | 列名・型・順序をまとめてスキーマと呼ぶ。実行側はそのまま。 |
| `schema` | `transformer` | `transform` | 名詞で宣言し、動詞で実行する。規則自体が処理を行うようにも読める。 |
| `schema` | `trans` | `transform` | 宣言を短くできる。初見で略語の意味が伝わるか。 |
| `csv` | `trans` | `transform` | CSV に馴染みのある人が読みやすいか。データ本体との区別はつくか。 |
| `schema` | `mapping` | `transform` | 列の対応が明確。複数列から値を導出する規則も自然に表せるか。 |

## 決定

CSV Transformation Language の二つの名詞をそのまま宣言に使う。
`csv` で入出力の構造を、`transformation` でその間の変換規則を定義する。

```elixir
csv rakuten do
  integer "利用金額"
end

csv normalized do
  integer "金額"
end

transformation rakuten_normalize do
  from rakuten
  to normalized

  resolve "金額", column("利用金額")
end
```

- `csv` は列名・型・順序を含む CSV 全体の構造を指す。定義を書く人は、入出力の CSV に名前を付け、その名前を `from` と `to` で参照できる。
- `transformation` は変換規則そのものを表す。宣言の先頭に一度だけ書くので、長さよりも略語の解釈を要しないことを優先した。
- アプリケーションは動詞の `transform` で変換を実行する。呼び出しだけで CSV に何をするかが分かり、行単位の `transform_row/2` とも対応する。

```elixir
Csvtl.transform(csv, Card.rakuten_normalize())
```

PR #4 からの移行では `header` を `csv`、宣言の `transform` を `transformation`、
実行の `Csvtl.run/2` を `Csvtl.transform/2` に変更する。変換規則は引き続き値として渡せる。
