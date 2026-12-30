defmodule Csvtl.DateFormatTest do
  use ExUnit.Case, async: true
  import Csvtl

  csv source do
    date "利用日", format: "yyyy/mm/dd"
    text "店名"
  end

  csv result do
    date "日付", format: "yyyy-mm-dd"
    text "表示日"
    text "摘要"
  end

  transformation normalize do
    from source
    to result
    resolve "日付", column("利用日")

    resolve "表示日", column("利用日") do
      date -> format_date(date, "yyyy/mm/dd")
    end

    resolve "摘要" do
      row -> return String.trim(row["店名"])
    end
  end

  transformation reverse_dates do
    from result
    to source
    resolve "利用日", column("日付")
    resolve "店名", column("摘要")
  end

  test "converts both date formats and unwraps successful results" do
    output = transform("利用日,店名\n2024/02/29, 書店 \n", normalize())
    assert output == "日付,表示日,摘要\r\n2024-02-29,2024/02/29,書店\r\n"
    assert transform(output, reverse_dates()) == "利用日,店名\r\n2024/02/29,書店\r\n"
  end

  test "requires the declared separator, fixed widths and a real date" do
    for input <- ["2025/02/29", "2024-02-29", "2024/2/29", "2024/02-29", "2024/02/29x"] do
      assert_raise ArgumentError, fn -> transform("利用日,店名\n#{input},書店", normalize()) end
    end

    assert_raise ArgumentError, fn -> transform("日付,表示日,摘要\n2024/02/29,,書店", reverse_dates()) end
  end

  test "date declarations reject unsupported formats during expansion" do
    declaration =
      quote do
        Csvtl.csv invalid do
          date "日付", format: "dd/mm/yyyy"
        end
      end

    assert_raise ArgumentError, ~r/date format/, fn -> Macro.expand_once(declaration, __ENV__) end
  end

  test "helpers return results and a failed resolver identifies its output column" do
    assert Csvtl.return(10) == {:ok, 10}
    assert format_date(~D[2026-01-02], "yyyy-mm-dd") == {:ok, "2026-01-02"}
    assert format_date(~D[2026-01-02], "invalid") == {:error, :invalid_format}
    assert format_date(nil, "yyyy-mm-dd") == {:error, :invalid_date}

    assert_raise ArgumentError, ~r/表示日.*invalid_date/, fn ->
      transform_row(%{"利用日" => nil, "店名" => "書店"}, normalize())
    end
  end
end
