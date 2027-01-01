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
    assert Map.delete(input, :records) == rule.from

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

    assert input.records == [
             first,
             second,
             %{"利用金額" => 1200, "利用日" => ~D[2026-01-02], "利用店名・商品名" => "書店"}
           ]
  end

  test "transform preserves invalid records in place and converts valid records on either side" do
    rule = Card.rakuten_normalize()

    text = """
    利用日,利用店名・商品名,利用金額
    2026/01/01,書店,500
    2026/01/02,書店,abc
    2026/01/03,書店,1200
    2026/02/30,書店,300
    """

    assert {:invalid, input} = Csvtl.parse(text, rule.from)
    assert [_, bad_amount, _, bad_date] = input.records
    assert {:invalid, output} = Csvtl.transform(input, rule)
    assert Map.delete(output, :records) == rule.to
    assert [%{"金額" => 500}, ^bad_amount, %{"金額" => 1200}, ^bad_date] = output.records
    assert Csvtl.unparse(output) == {:error, {:record_errors, [{2, bad_amount}, {4, bad_date}]}}
    assert Csvtl.transform(text, rule) == {:invalid, output}
  end

  test "correcting the last invalid cell allows transformation" do
    rule = Card.rakuten_normalize()
    text = "利用日,利用店名・商品名,利用金額\n2026/01/02,書店,abc"
    assert {:invalid, data} = Csvtl.parse(text, rule.from)
    assert [record] = data.records
    corrected = %{data | records: [%{record | "利用金額" => 1200}]}
    assert {:ok, %{records: [%{"金額" => 1200}]}} = Csvtl.transform(corrected, rule)
  end

  test "missing resolvers take precedence over invalid input cells" do
    rule = Card.rakuten_normalize()
    text = "利用日,利用店名・商品名,利用金額\n2026/01/02,書店,abc"
    incomplete = %{rule | resolvers: List.keydelete(rule.resolvers, "摘要", 0)}
    assert {:error, {:missing_resolvers, ["摘要"]}} = Csvtl.transform(text, incomplete)
  end

  test "empty table retains declared header order" do
    assert {:ok, data} = Csvtl.parse("利用金額,利用日,利用店名・商品名", Card.rakuten())
    assert data.records == []
    assert Csvtl.unparse(data) == {:ok, "利用日,利用店名・商品名,利用金額\r\n"}
  end

  test "rejects malformed CSV, duplicate column names and mismatched record widths" do
    header = "利用日,利用店名・商品名,利用金額"
    assert {:error, :invalid_csv} = Csvtl.parse(header <> "\n\"open", Card.rakuten())

    assert {:error, {:duplicate_column_names, ["利用日"]}} =
             Csvtl.parse(header <> ",利用日", Card.rakuten())

    assert {:error, {:wrong_column_count, 1}} =
             Csvtl.parse(header <> "\nshort\n2026/01/02,書店,1", Card.rakuten())
  end

  test "wrong output types are record errors and cannot be written" do
    rule = Card.rakuten_normalize()

    invalid = %{
      rule
      | resolvers: List.keystore(rule.resolvers, "金額", 0, {"金額", fn _ -> "1200" end})
    }

    assert {:ok, data} = Csvtl.parse("利用日,利用店名・商品名,利用金額\n2026/01/02,書店,1200", rule.from)

    assert {:invalid, output} = Csvtl.transform(data, invalid)
    assert [record] = output.records
    assert record["店名"] == "書店"
    assert record["金額"] == %InvalidValue{reason: {:expected, :integer}, raw: "1200"}
    assert Csvtl.unparse(output) == {:error, {:record_errors, [{1, record}]}}
  end

  test "unparse validates edited values and formats the other cells" do
    assert {:ok, data} = Csvtl.parse("利用日,利用店名・商品名,利用金額\n2026/01/02,書店,1200", Card.rakuten())
    assert [record] = data.records
    edited = %{data | records: [%{record | "利用金額" => "1200"}]}

    expected = %{
      "利用日" => "2026/01/02",
      "利用店名・商品名" => "書店",
      "利用金額" => %InvalidValue{reason: {:expected, :integer}, raw: "1200"}
    }

    assert Csvtl.unparse(edited) == {:error, {:record_errors, [{1, expected}]}}
  end

  test "table errors are returned before evaluating rules" do
    rule = Card.rakuten_normalize()
    data = Map.put(rule.to, :records, [])
    assert {:error, :incompatible_schema} = Csvtl.transform(data, rule)

    assert {:error, {:missing_resolvers, ["摘要"]}} =
             Csvtl.transform(Map.put(rule.from, :records, []), %{
               rule
               | resolvers: List.keydelete(rule.resolvers, "摘要", 0)
             })
  end
end
