defmodule Csvtl.TransformTest do
  use ExUnit.Case, async: true

  test "column returns a reusable accessor for a typed row" do
    amount = Csvtl.column("利用金額")
    assert amount.(%{"利用金額" => 1200}) == 1200
    assert amount.(%{"利用金額" => -50}) == -50
  end

  test "transforms CSV by column name and emits the declared output order" do
    input = """
    利用金額,利用日,利用店名・商品名
    1200,2026-12-25, ローソン\s
    -50,2026-12-26,"本,文具"
    """

    output = Csvtl.transform(input, Fixtures.Card.rakuten_normalize())

    assert NimbleCSV.RFC4180.parse_string(output, skip_headers: false) == [
             ["利用日", "店名", "ジャンル", "金額", "取引区分", "摘要"],
             ["2026-12-25", "ローソン", "コンビニ", "1200", "支払い", "ローソン（1200円）"],
             ["2026-12-26", "本,文具", "雑費", "-50", "返金", "本,文具（-50円）"]
           ]
  end

  defmodule Summary do
    import Csvtl

    csv source do
      integer "金額"
    end

    csv result do
      text "取引区分"
      integer "金額"
    end

    transformation summarize do
      from source
      to result

      resolve "金額", column("金額") do
        amount -> abs(amount)
      end

      resolve "取引区分" do
        %{"金額" => 0} -> "無料"
        %{"金額" => amount} when amount < 0 -> "返金"
        _ -> "支払い"
      end
    end
  end

  test "each rule sees the original row and the output CSV definition determines output order" do
    output = Csvtl.transform("金額\n-50\n0\n20\n", Summary.summarize())

    assert NimbleCSV.RFC4180.parse_string(output, skip_headers: false) == [
             ["取引区分", "金額"],
             ["返金", "50"],
             ["無料", "0"],
             ["支払い", "20"]
           ]
  end
end
