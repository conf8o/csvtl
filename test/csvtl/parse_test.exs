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

    assert {:ok,
            %{
              headers: ["評価", "日付", "備考"],
              rows: [
                %{result: {:ok, %{"評価" => 1, "日付" => ~D[2024-02-29]}}},
                %{
                  raw: ["0", "2025-02-29", "x"],
                  result:
                    {:error,
                     [
                       %{column: "日付", reason: :invalid_date},
                       %{column: "評価", reason: :below_min}
                     ]}
                },
                %{result: {:ok, %{"評価" => 5}}}
              ]
            }} = Csvtl.parse(csv, copy().from)

    assert_raise ArgumentError, fn -> transform(csv, copy()) end
  end

  test "ヘッダー位置を上書きでき、列数と値の不正は行ごとに返す" do
    input = "日付,評価\n2026-01-01\n2026-01-01,6\n2026-01-01,x"

    assert {:ok,
            %{
              rows: [
                %{result: {:error, [%{reason: :column_count}]}},
                %{result: {:error, [%{reason: :above_max}]}},
                %{result: {:error, [%{reason: :invalid_integer}]}}
              ]
            }} = Csvtl.parse(input, ratings(), header_line: 1)
  end

  test "ファイル単位の失敗を区別する" do
    assert {:error, :missing_header} = Csvtl.parse("", ratings())
    assert {:error, {:missing_columns, ["評価"]}} = Csvtl.parse("a\n日付", ratings())
    assert {:error, {:duplicate_columns, ["評価"]}} = Csvtl.parse("a\n日付,評価,評価", ratings())
    assert {:error, :invalid_csv} = Csvtl.parse("a\n日付,評価\n\"oops", ratings())
  end

  test "出力側でも制約を適用する" do
    rule = %{copy() | resolvers: [{"日付", column("日付")}, {"評価", fn _ -> 6 end}]}
    assert_raise ArgumentError, ~r/評価/, fn -> transform("a\n日付,評価\n2026-01-02,5", rule) end
  end

  test "BOM 付きのヘッダーだけなら明細は空になる" do
    assert {:ok, %{headers: ["日付", "評価"], rows: []}} ==
             Csvtl.parse("\uFEFF日付,評価\r\n", ratings(), header_line: 1)

    assert {:error, :invalid_encoding} = Csvtl.parse(<<255>>, ratings(), header_line: 1)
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
                %{result: {:ok, %{"増減" => -1}}},
                %{result: {:error, [%{reason: :below_min}]}}
              ]
            }} =
             Csvtl.parse("増減\n-1\n-2", adjustments())
  end
end
