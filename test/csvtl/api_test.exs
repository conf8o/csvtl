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

    assert {:ok, input} = Csvtl.parse(text, rule.from)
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

    assert {:ok, output} = Csvtl.transform(input, rule)
    assert Map.delete(output, :rows) == rule.to
    assert [^first, ^second, %{"金額" => 1200}] = output.rows
    assert {:error, {:row_errors, [{1, ^first}, {2, ^second}]}} = Csvtl.unparse(output)
    assert Csvtl.transform(text, rule) == Csvtl.unparse(output)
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

    assert {:ok,
            %{
              rows: [
                %{"店名" => "書店", "金額" => %InvalidValue{reason: {:expected, :integer}, raw: "1200"}}
              ]
            }} =
             Csvtl.transform(data, invalid)

    assert {:error,
            {:row_errors,
             [{1, %{"利用金額" => %InvalidValue{reason: {:expected, :integer}, raw: "1200"}}}]}} =
             Csvtl.unparse(%{data | rows: [%{"利用金額" => "1200"}]})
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
