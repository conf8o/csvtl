defmodule Fixtures.Card do
  import Csvtl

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

  transformation rakuten_normalize do
    from rakuten
    to transaction

    resolve "利用日", column("利用日")

    # 関数のように値を受け取って加工する
    resolve "店名", column("利用店名・商品名") do
      shop -> String.trim(shop)
    end

    resolve "ジャンル", column("利用店名・商品名") do
      shop ->
        if String.contains?(shop, ["セブン-イレブン", "ローソン", "ファミリーマート"]) do
          "コンビニ"
        else
          "雑費"
        end
    end

    resolve "金額", column("利用金額")

    # case のようにパターンとガードで分岐する
    resolve "取引区分", column("利用金額") do
      0 -> "無料"
      amount when amount < 0 -> "返金"
      _ -> "支払い"
    end

    # 第2引数を省略すると、入力行全体を受け取る
    resolve "摘要" do
      record ->
        shop = String.trim(record["利用店名・商品名"])
        "#{shop}（#{record["利用金額"]}円）"
    end
  end
end
