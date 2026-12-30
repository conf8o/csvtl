defmodule Csvtl.DSLTest do
  use ExUnit.Case, async: true
  alias Fixtures.Card

  defmodule Example do
    import Csvtl

    csv ordered do
      options do
        header_line 3
      end

      text "店名"
      integer "金額"
    end
  end

  test "leading options preserve column order" do
    assert Example.ordered() == %{
             options: [header_line: 3],
             columns: [
               %{name: "店名", type: :text, rules: []},
               %{name: "金額", type: :integer, rules: []}
             ]
           }

    refute function_exported?(Example, :ordered, 1)
  end

  test "rejects options after a column declaration" do
    require Csvtl

    declaration =
      quote do
        Csvtl.csv invalid do
          text "店名"

          options do
            header_line 3
          end
        end
      end

    assert_raise ArgumentError, ~r/options block must precede/, fn ->
      Macro.expand_once(declaration, __ENV__)
    end
  end

  test "CSV definitions retain types and declaration order and can be referenced by name" do
    assert Card.rakuten().options == [header_line: 1]

    assert [%{name: "利用日", type: :date, rules: [format: "yyyy/mm/dd"]} | _] =
             Card.rakuten().columns

    transformation = Card.rakuten_normalize()
    assert transformation.from == Card.rakuten()
    assert transformation.to == Card.transaction()
  end

  test "the documented transformation copies, trims, classifies and combines typed values" do
    row = %{"利用日" => ~D[2026-12-25], "利用店名・商品名" => " ローソン ", "利用金額" => 1200}

    assert convert(row) == %{
             "利用日" => ~D[2026-12-25],
             "店名" => "ローソン",
             "ジャンル" => "コンビニ",
             "金額" => 1200,
             "取引区分" => "支払い",
             "摘要" => "ローソン（1200円）"
           }
  end

  test "clauses match in order, including guards and default" do
    for {amount, category} <- [{0, "無料"}, {-50, "返金"}, {50, "支払い"}] do
      row = %{"利用日" => ~D[2026-12-25], "利用店名・商品名" => "書店", "利用金額" => amount}

      assert %{"取引区分" => ^category, "ジャンル" => "雑費"} =
               convert(row)
    end
  end

  defp convert(row) do
    data = Map.put(Card.rakuten(), :rows, [{:ok, row}])
    assert {:ok, %{rows: [{:ok, converted}]}} = Csvtl.transform(data, Card.rakuten_normalize())
    converted
  end
end
