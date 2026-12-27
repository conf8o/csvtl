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
