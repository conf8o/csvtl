defmodule Csvtl.ParseTest do
  use ExUnit.Case, async: true
  alias Csvtl.InvalidValue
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
    assert ratings().schema == [
             %{name: "日付", type: :date, rules: [format: "yyyy-mm-dd"]},
             %{name: "評価", type: :integer, rules: [min: 1, max: 5]}
           ]

    csv = "注記\n評価,日付,備考\n1,2024-02-29,ok\n0,2025-02-29,x\n5,2026-01-02,ok"

    assert {:invalid, data} = Csvtl.parse(csv, copy().from)
    assert data.options == [header_line: 2]
    assert data.schema == ratings().schema

    errors = %{
      "日付" => %InvalidValue{reason: :invalid_date, raw: "2025-02-29"},
      "評価" => %InvalidValue{reason: :below_min, raw: "0"}
    }

    assert data.records == [
             %{"評価" => 1, "日付" => ~D[2024-02-29]},
             errors,
             %{"評価" => 5, "日付" => ~D[2026-01-02]}
           ]

    assert transform(csv, copy()) == {:invalid, data}
  end

  test "フィールド数が合わない最初の明細番号を返す" do
    for record <- ["2026-01-01", "2026-01-01,3,extra"] do
      input = "注記\n日付,評価\n2026-01-01,3\n#{record}"
      assert {:error, {:wrong_field_count, 2}} = Csvtl.parse(input, ratings())
    end
  end

  test "不正なセルと同じ行の日付は型変換した値で取得できる" do
    input = "注記\n日付,評価\n2026-01-01,6\n2026-01-01,x"
    assert {:invalid, data} = Csvtl.parse(input, ratings())

    assert data.records == [
             %{"日付" => ~D[2026-01-01], "評価" => %InvalidValue{reason: :above_max, raw: "6"}},
             %{"日付" => ~D[2026-01-01], "評価" => %InvalidValue{reason: :invalid_integer, raw: "x"}}
           ]

    refute function_exported?(Csvtl, :parse, 3)
  end

  test "ファイル単位の失敗を区別する" do
    assert {:error, {:missing_header, 2}} = Csvtl.parse("", ratings())
    assert {:error, {:missing_column_names, ["評価"]}} = Csvtl.parse("a\n日付", ratings())
    assert {:error, {:duplicate_column_names, ["評価"]}} = Csvtl.parse("a\n日付,評価,評価", ratings())
    assert {:error, :invalid_csv} = Csvtl.parse("a\n日付,評価\n\"oops", ratings())
  end

  test "出力側でも制約を適用する" do
    rule = %{copy() | resolvers: [{"日付", column("日付")}, {"評価", fn _ -> 6 end}]}
    text = "a\n日付,評価\n2026-01-02,5"

    assert {:invalid, %{records: [%{"評価" => %InvalidValue{reason: :above_max, raw: 6}}]}} =
             transform(text, rule)

    assert {:ok, data} = parse(text, ratings())
    invalid = %{data | records: [%{"日付" => ~D[2026-01-02], "評価" => 0}]}

    assert {:error,
            {:record_errors,
             [{1, %{"日付" => "2026-01-02", "評価" => %InvalidValue{reason: :below_min, raw: 0}}}]}} =
             unparse(invalid)
  end

  test "BOM 付きのヘッダーだけなら明細は空になる" do
    assert {:ok, %{records: []}} = Csvtl.parse("注記\n\uFEFF日付,評価\r\n", ratings())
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
    assert {:invalid,
            %{
              records: [
                %{"増減" => -1},
                %{"増減" => %InvalidValue{reason: :below_min, raw: "-2"}}
              ]
            }} =
             Csvtl.parse("増減\n-1\n-2", adjustments())
  end
end
