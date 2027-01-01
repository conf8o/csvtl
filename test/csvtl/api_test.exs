defmodule Csvtl.ApiTest do
  use ExUnit.Case, async: true
  alias Csvtl.InvalidValue
  alias Fixtures.Card

  test "parse keeps typed values alongside invalid values in input order" do
    rule = Card.rakuten_normalize()

    text = """
    利用金額,利用店名・商品名,利用日
    abc,書店,2026/02/30
    12x,書店,2026/01/01
    1200,書店,2026/01/02
    """

    assert {:invalid, input} = Csvtl.parse(text, rule.from)
    assert Map.delete(input, :rows) == rule.from

    first = %{
      "利用店名・商品名" => "書店",
      "利用金額" => %InvalidValue{reason: :invalid_integer, raw: "abc"},
      "利用日" => %InvalidValue{reason: :invalid_date, raw: "2026/02/30"}
    }

    second = %{
      "利用日" => ~D[2026-01-01],
      "利用店名・商品名" => "書店",
      "利用金額" => %InvalidValue{reason: :invalid_integer, raw: "12x"}
    }

    assert input.rows == [
             first,
             second,
             %{"利用金額" => 1200, "利用日" => ~D[2026-01-02], "利用店名・商品名" => "書店"}
           ]
  end

  test "transform preserves invalid rows in place and converts valid rows on either side" do
    rule = Card.rakuten_normalize()

    text = """
    利用日,利用店名・商品名,利用金額
    2026/01/01,書店,500
    2026/01/02,書店,abc
    2026/01/03,書店,1200
    2026/02/30,書店,300
    """

    assert {:invalid, input} = Csvtl.parse(text, rule.from)
    assert [_, bad_amount, _, bad_date] = input.rows
    assert {:invalid, output} = Csvtl.transform(input, rule)
    assert Map.delete(output, :rows) == rule.to
    assert [%{"金額" => 500}, ^bad_amount, %{"金額" => 1200}, ^bad_date] = output.rows
    assert Csvtl.unparse(output) == {:error, {:row_errors, [{2, bad_amount}, {4, bad_date}]}}
    assert Csvtl.transform(text, rule) == {:invalid, output}
  end

  test "correcting the last invalid cell allows transformation" do
    rule = Card.rakuten_normalize()
    text = "利用日,利用店名・商品名,利用金額\n2026/01/02,書店,abc"
    assert {:invalid, data} = Csvtl.parse(text, rule.from)
    assert [row] = data.rows
    corrected = %{data | rows: [%{row | "利用金額" => 1200}]}
    assert {:ok, %{rows: [%{"金額" => 1200}]}} = Csvtl.transform(corrected, rule)
  end

  test "missing resolvers take precedence over invalid input cells" do
    rule = Card.rakuten_normalize()
    text = "利用日,利用店名・商品名,利用金額\n2026/01/02,書店,abc"
    incomplete = %{rule | resolvers: List.keydelete(rule.resolvers, "摘要", 0)}
    assert {:error, {:missing_resolvers, ["摘要"]}} = Csvtl.transform(text, incomplete)
  end

  test "empty table retains declared header order" do
    assert {:ok, data} = Csvtl.parse("利用金額,利用日,利用店名・商品名", Card.rakuten())
    assert data.rows == []
    assert Csvtl.unparse(data) == {:ok, "利用日,利用店名・商品名,利用金額\r\n"}
  end

  test "rejects malformed CSV, ambiguous headers and mismatched record widths" do
    header = "利用日,利用店名・商品名,利用金額"
    assert {:error, :invalid_csv} = Csvtl.parse(header <> "\n\"open", Card.rakuten())
    assert {:error, {:duplicate_columns, ["利用日"]}} = Csvtl.parse(header <> ",利用日", Card.rakuten())

    assert {:error, {:wrong_column_count, 1}} =
             Csvtl.parse(header <> "\nshort\n2026/01/02,書店,1", Card.rakuten())
  end

  test "wrong output types are row errors and cannot be written" do
    rule = Card.rakuten_normalize()

    invalid = %{
      rule
      | resolvers: List.keystore(rule.resolvers, "金額", 0, {"金額", fn _ -> "1200" end})
    }

    assert {:ok, data} = Csvtl.parse("利用日,利用店名・商品名,利用金額\n2026/01/02,書店,1200", rule.from)

    assert {:invalid, output} = Csvtl.transform(data, invalid)
    assert [row] = output.rows
    assert row["店名"] == "書店"
    assert row["金額"] == %InvalidValue{reason: {:expected, :integer}, raw: "1200"}
    assert Csvtl.unparse(output) == {:error, {:row_errors, [{1, row}]}}
  end

  test "unparse validates edited values and formats the other cells" do
    assert {:ok, data} = Csvtl.parse("利用日,利用店名・商品名,利用金額\n2026/01/02,書店,1200", Card.rakuten())
    assert [row] = data.rows
    edited = %{data | rows: [%{row | "利用金額" => "1200"}]}

    expected = %{
      "利用日" => "2026/01/02",
      "利用店名・商品名" => "書店",
      "利用金額" => %InvalidValue{reason: {:expected, :integer}, raw: "1200"}
    }

    assert Csvtl.unparse(edited) == {:error, {:row_errors, [{1, expected}]}}
  end

  test "table errors are returned before evaluating rules" do
    rule = Card.rakuten_normalize()
    data = Map.put(rule.to, :rows, [])
    assert {:error, :incompatible_columns} = Csvtl.transform(data, rule)

    assert {:error, {:missing_resolvers, ["摘要"]}} =
             Csvtl.transform(Map.put(rule.from, :rows, []), %{
               rule
               | resolvers: List.keydelete(rule.resolvers, "摘要", 0)
             })
  end
end
