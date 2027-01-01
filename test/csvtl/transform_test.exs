defmodule Csvtl.TransformTest do
  use ExUnit.Case, async: true
  alias Csvtl.InvalidValue

  test "column returns a reusable accessor for a typed record" do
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

    assert {:ok, output} = Csvtl.transform(input, Fixtures.Card.rakuten_normalize())

    assert NimbleCSV.RFC4180.parse_string(output, skip_headers: false) == [
             ["利用日", "店名", "ジャンル", "金額", "取引区分", "摘要"],
             ["2026/12/25", "ローソン", "コンビニ", "1200", "支払い", "ローソン（1200円）"],
             ["2026/12/26", "本,文具", "雑費", "-50", "返金", "本,文具（-50円）"]
           ]
  end

  test "default date columns reject hyphenated input" do
    input = "利用日,利用店名・商品名,利用金額\n2026-12-25,書店,1200\n"

    assert {:invalid, %{records: [%{"利用日" => %InvalidValue{reason: :invalid_format}}]}} =
             Csvtl.transform(input, Fixtures.Card.rakuten_normalize())
  end

  test "header_line counts physical lines including quoted metadata and blank lines" do
    metadata = "注記,\"前半\n後半\"\n前置き,\"不正\n\n"
    table = "利用日,利用店名・商品名,利用金額\r\n2026/12/25,\"本,文具\r\nその他\",1200\r\n"
    rule = Fixtures.Card.rakuten_normalize()
    definition = %{rule.from | options: [header_line: 5]}
    assert {:ok, data} = Csvtl.parse(metadata <> table, definition)
    assert Csvtl.unparse(data) == {:ok, table}
  end

  test "rejects invalid DSL header position" do
    require Csvtl

    declaration =
      quote do
        Csvtl.csv invalid do
          options do
            header_line 0
          end

          integer "金額"
        end
      end

    assert_raise ArgumentError, ~r/header_line must be a positive integer/, fn ->
      Macro.expand_once(declaration, __ENV__)
    end
  end

  test "reports missing column names even without data records" do
    assert {:error, {:missing_column_names, ["利用金額"]}} =
             Csvtl.transform("利用日,利用店名・商品名\n", Fixtures.Card.rakuten_normalize())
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

  test "CSV header_line applies only to input and cannot be overridden per file" do
    table = "金額\r\n1200\r\n"
    assert Csvtl.transform("カード\n期間\n注記\n\n" <> table, Summary.normalize()) == {:ok, table}
    assert Csvtl.transform(table, Summary.normalize()) == {:error, {:missing_header, 5}}
    refute function_exported?(Csvtl, :transform, 3)
    refute function_exported?(Csvtl, :transform_row, 2)
  end

  test "each rule sees the original record and the output CSV definition determines output order" do
    assert {:ok, output} = Csvtl.transform("金額\n-50\n0\n20\n", Summary.summarize())

    assert NimbleCSV.RFC4180.parse_string(output, skip_headers: false) == [
             ["取引区分", "金額"],
             ["返金", "50"],
             ["無料", "0"],
             ["支払い", "20"]
           ]
  end
end
