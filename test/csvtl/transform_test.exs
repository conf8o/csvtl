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
    1200,2026/12/25, ローソン\s
    -50,2026/12/26,"本,文具"
    """

    output = Csvtl.transform(input, Fixtures.Card.rakuten_normalize())

    assert NimbleCSV.RFC4180.parse_string(output, skip_headers: false) == [
             ["利用日", "店名", "ジャンル", "金額", "取引区分", "摘要"],
             ["2026/12/25", "ローソン", "コンビニ", "1200", "支払い", "ローソン（1200円）"],
             ["2026/12/26", "本,文具", "雑費", "-50", "返金", "本,文具（-50円）"]
           ]
  end

  test "default date columns reject hyphenated input" do
    input = "利用日,利用店名・商品名,利用金額\n2026-12-25,書店,1200\n"

    assert_raise ArgumentError, ~r{yyyy/mm/dd}, fn ->
      Csvtl.transform(input, Fixtures.Card.rakuten_normalize())
    end
  end

  test "starts parsing at the specified line after metadata and a blank line" do
    metadata = "明細種別,カード\r\n対象期間,2026年12月\r\n注記,\"CSV形式外の前置き\r\n\r\n"
    table = "利用日,利用店名・商品名,利用金額\r\n2026/12/25,\"本,文具\r\nその他\",1200\r\n"
    transform = Fixtures.Card.rakuten_normalize()

    assert Csvtl.transform(metadata <> table, transform, header_line: 5) ==
             Csvtl.transform(table, transform)
  end

  test "header_line counts physical lines inside quoted metadata" do
    metadata = "注記,\"前半\n後半\"\n"
    table = "利用日,利用店名・商品名,利用金額\n2026/12/25,書店,1200\n"
    transform = Fixtures.Card.rakuten_normalize()

    assert Csvtl.transform(metadata <> table, transform, header_line: 3) ==
             Csvtl.transform(table, transform)
  end

  test "rejects an invalid or missing header line" do
    input = "利用日,利用店名・商品名,利用金額\n2026/12/25,ローソン,1200\n"
    transform = Fixtures.Card.rakuten_normalize()

    assert_raise ArgumentError, ~r/header_line must be a positive integer/, fn ->
      Csvtl.transform(input, transform, header_line: 0)
    end

    assert_raise ArgumentError, ~r/no CSV header at header_line 3/, fn ->
      Csvtl.transform(input, transform, header_line: 3)
    end
  end

  test "reports missing input columns even when the specified header has no data rows" do
    input = "対象期間,2026年12月\n利用日,利用店名・商品名\n"

    assert_raise ArgumentError, ~r/header_line 2.*利用金額/, fn ->
      Csvtl.transform(input, Fixtures.Card.rakuten_normalize(), header_line: 2)
    end
  end

  defmodule Summary do
    import Csvtl

    csv statement do
      options do
        header_line 5
      end

      integer "金額"
    end

    transformation normalize do
      from statement
      to statement
      resolve "金額", column("金額")
    end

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

  test "CSV header_line applies only to input and can be overridden per file" do
    table = "金額\r\n1200\r\n"
    assert Csvtl.transform("カード\n期間\n注記\n\n" <> table, Summary.normalize()) == table
    assert Csvtl.transform(table, Summary.normalize(), header_line: 1) == table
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
