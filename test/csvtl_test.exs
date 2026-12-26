defmodule CsvtlTest do
  use ExUnit.Case, async: true

  alias NimbleCSV.RFC4180, as: CSV

  test "round-trips CSV rows with commas and quotes in fields" do
    rows = [["名前", "メモ"], ["猫", ~s(1, 2, "3")]]
    csv = rows |> CSV.dump_to_iodata() |> IO.iodata_to_binary()

    assert CSV.parse_string(csv, skip_headers: false) == rows
  end
end
