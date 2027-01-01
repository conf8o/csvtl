defmodule Csvtl.DateFormatTest do
  use ExUnit.Case, async: true
  alias Csvtl.InvalidValue
  import Csvtl

  csv source do
    date "利用日", format: "yyyy/mm/dd"
    text "店名"
  end

  csv result do
    date "日付", format: "yyyy-mm-dd"
    text "摘要"
  end

  transformation normalize do
    from source
    to result
    resolve "日付", column("利用日")

    resolve "摘要" do
      %{"店名" => ""} -> {:error, :empty_shop}
      record -> outcome String.trim(record["店名"])
    end
  end

  transformation mixed do
    from source
    to result
    resolve "日付", column("利用日")

    resolve "摘要", column("店名") do
      "" ->
        outcome {:error, :empty_shop}

      "書店" ->
        outcome {:ok, "本"}

      shop ->
        name = String.trim(shop)
        String.upcase(name)
    end
  end

  test "one resolver can mix explicit results with an implicit last expression" do
    input = "利用日,店名\n2024/02/29,書店\n2024/03/01, cafe \n"
    assert transform(input, mixed()) == {:ok, "日付,摘要\r\n2024-02-29,本\r\n2024-03-01,CAFE\r\n"}

    assert {:invalid, %{records: [%{"摘要" => %InvalidValue{reason: :empty_shop, raw: nil}}]}} =
             transform("利用日,店名\n2024/02/29,\n", mixed())
  end

  transformation reverse_dates do
    from result
    to source
    resolve "利用日", column("日付")
    resolve "店名", column("摘要")
  end

  test "converts both date formats and unwraps successful results" do
    assert {:ok, output} = transform("利用日,店名\n2024/02/29, 書店 \n", normalize())
    assert output == "日付,摘要\r\n2024-02-29,書店\r\n"
    assert transform(output, reverse_dates()) == {:ok, "利用日,店名\r\n2024/02/29,書店\r\n"}
  end

  test "requires the declared separator, fixed widths and a real date" do
    cases = [
      {"2025/02/29", :invalid_date},
      {"2024-02-29", :invalid_format},
      {"2024/2/29", :invalid_format},
      {"2024/02-29", :invalid_format},
      {"2024/02/29x", :invalid_format}
    ]

    for {input, reason} <- cases do
      assert {:invalid, %{records: [record]}} = transform("利用日,店名\n#{input},書店", normalize())
      assert record["利用日"] == %InvalidValue{reason: reason, raw: input}
    end

    assert {:invalid, %{records: [record]}} = transform("日付,摘要\n2024/02/29,書店", reverse_dates())
    assert record["日付"] == %InvalidValue{reason: :invalid_format, raw: "2024/02/29"}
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

  test "outcome preserves existing results" do
    assert outcome(10) == {:ok, 10}
    assert outcome({:ok, 10}) == {:ok, 10}
    assert outcome({:error, :empty_shop}) == {:error, :empty_shop}
  end

  test "failed results identify the output column" do
    assert {:ok, data} = parse("利用日,店名\n2026/01/02,\n2026/01/03,書店", source())

    assert {:invalid,
            %{
              records: [
                %{"摘要" => %InvalidValue{reason: :empty_shop, raw: nil}},
                %{"摘要" => "書店"}
              ]
            }} =
             transform(data, normalize())
  end
end
