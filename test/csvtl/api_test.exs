defmodule Csvtl.ApiTest do
  use ExUnit.Case, async: true
  alias Fixtures.Card

  test "parse keeps typed rows and retains every cell result on failed rows in input order" do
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
      "利用店名・商品名" => {:ok, "書店"},
      "利用金額" => {:error, %{reason: :invalid_integer, raw: "abc"}},
      "利用日" => {:error, %{reason: :invalid_date, raw: "2026/02/30"}}
    }

    second = %{
      "利用日" => {:ok, ~D[2026-01-01]},
      "利用店名・商品名" => {:ok, "書店"},
      "利用金額" => {:error, %{reason: :invalid_integer, raw: "12x"}}
    }

    assert input.rows == [
             {:error, first},
             {:error, second},
             {:ok, %{"利用金額" => 1200, "利用日" => ~D[2026-01-02], "利用店名・商品名" => "書店"}}
           ]

    assert {:ok, output} = Csvtl.transform(input, rule)
    assert Map.delete(output, :rows) == rule.to
    assert [{:error, ^first}, {:error, ^second}, {:ok, %{"金額" => 1200}}] = output.rows
    assert {:error, {:row_errors, [{1, ^first}, {2, ^second}]}} = Csvtl.unparse(output)
    assert Csvtl.transform(text, rule) == Csvtl.unparse(output)
  end

  test "empty table retains declared header order" do
    assert {:ok, data} = Csvtl.parse("利用金額,利用日,利用店名・商品名", Card.rakuten())
    assert data.rows == []
    assert Csvtl.unparse(data) == {:ok, "利用日,利用店名・商品名,利用金額\r\n"}
  end

  test "distinguishes malformed CSV and ambiguous headers from row errors" do
    header = "利用日,利用店名・商品名,利用金額"
    assert {:error, :invalid_csv} = Csvtl.parse(header <> "\n\"open", Card.rakuten())
    assert {:error, {:duplicate_columns, ["利用日"]}} = Csvtl.parse(header <> ",利用日", Card.rakuten())

    assert {:ok, %{rows: [{:error, :wrong_column_count}, {:ok, _}]}} =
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
                {:error,
                 %{"店名" => {:ok, "書店"}, "金額" => {:error, %{reason: {:expected, :integer}}}}}
              ]
            }} =
             Csvtl.transform(data, invalid)

    assert {:error, {:row_errors, [{1, %{"利用金額" => {:error, %{reason: {:expected, :integer}}}}}]}} =
             Csvtl.unparse(%{data | rows: [{:ok, %{"利用金額" => "1200"}}]})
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
