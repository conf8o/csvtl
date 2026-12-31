defmodule Csvtl.ParseTest do
  use ExUnit.Case, async: true
  import Csvtl

  csv ratings do
    options do
      header_line 2
    end

    date "日付", format: "yyyy-mm-dd"
    integer "評価", min: 1, max: 5
  end

  transformation copy do
    from ratings
    to ratings
    resolve "日付", column("日付")
    resolve "評価", column("評価")
  end

  test "定義に従って読み取り、失敗した行も入力順に保持する" do
    assert ratings().columns == [
             %{name: "日付", type: :date, rules: [format: "yyyy-mm-dd"]},
             %{name: "評価", type: :integer, rules: [min: 1, max: 5]}
           ]

    csv = "注記\n評価,日付,備考\n1,2024-02-29,ok\n0,2025-02-29,x\n5,2026-01-02,ok"

    assert {:ok, data} = Csvtl.parse(csv, copy().from)
    assert data.options == [header_line: 2]
    assert data.columns == ratings().columns

    errors = %{
      "日付" => {:error, %{reason: :invalid_date, raw: "2025-02-29"}},
      "評価" => {:error, %{reason: :below_min, raw: "0"}}
    }

    assert data.rows == [
             {:ok, %{"評価" => 1, "日付" => ~D[2024-02-29]}},
             {:error, errors},
             {:ok, %{"評価" => 5, "日付" => ~D[2026-01-02]}}
           ]

    assert transform(csv, copy()) == {:error, {:row_errors, [{2, errors}]}}
  end

  test "列数と値の不正は行ごとに返す" do
    input = "注記\n日付,評価\n2026-01-01\n2026-01-01,6\n2026-01-01,x"

    assert {:ok,
            %{
              rows: [
                {:error, :wrong_column_count},
                {:error, %{"評価" => {:error, %{reason: :above_max, raw: "6"}}}},
                {:error, %{"評価" => {:error, %{reason: :invalid_integer, raw: "x"}}}}
              ]
            }} = Csvtl.parse(input, ratings())

    refute function_exported?(Csvtl, :parse, 3)
  end

  test "ファイル単位の失敗を区別する" do
    assert {:error, {:missing_header, 2}} = Csvtl.parse("", ratings())
    assert {:error, {:missing_columns, ["評価"]}} = Csvtl.parse("a\n日付", ratings())
    assert {:error, {:duplicate_columns, ["評価"]}} = Csvtl.parse("a\n日付,評価,評価", ratings())
    assert {:error, :invalid_csv} = Csvtl.parse("a\n日付,評価\n\"oops", ratings())
  end

  test "出力側でも制約を適用する" do
    rule = %{copy() | resolvers: [{"日付", column("日付")}, {"評価", fn _ -> 6 end}]}
    text = "a\n日付,評価\n2026-01-02,5"

    assert {:error, {:row_errors, [{1, %{"評価" => {:error, %{reason: :above_max}}}}]}} =
             transform(text, rule)

    assert {:ok, data} = parse(text, ratings())
    invalid = %{data | rows: [{:ok, %{"日付" => ~D[2026-01-02], "評価" => 0}}]}

    assert {:error,
            {:row_errors,
             [{1, %{"日付" => {:ok, "2026-01-02"}, "評価" => {:error, %{reason: :below_min}}}}]}} =
             unparse(invalid)
  end

  test "BOM 付きのヘッダーだけなら明細は空になる" do
    assert {:ok, %{rows: []}} = Csvtl.parse("注記\n\uFEFF日付,評価\r\n", ratings())
    assert {:error, :invalid_encoding} = Csvtl.parse(<<255>>, adjustments())
  end

  test "上下限が逆転する定義を拒否する" do
    declaration =
      quote do
        Csvtl.csv invalid do
          integer "評価", min: 5, max: 1
        end
      end

    assert_raise ArgumentError, ~r/min must not exceed max/, fn ->
      Macro.expand_once(declaration, __ENV__)
    end
  end

  csv adjustments do
    integer "増減", min: -1
  end

  test "負の下限のみでも指定できる" do
    assert {:ok,
            %{
              rows: [
                {:ok, %{"増減" => -1}},
                {:error, %{"増減" => {:error, %{reason: :below_min, raw: "-2"}}}}
              ]
            }} =
             Csvtl.parse("増減\n-1\n-2", adjustments())
  end
end
