defmodule Csvtl.RowTest do
  use ExUnit.Case, async: true
  alias Csvtl.{InvalidValue, Row}

  test "不正値を修正すると行の判定も変わる" do
    row = %{"日付" => ~D[2026-01-01], "評価" => %InvalidValue{raw: "x", reason: :invalid_integer}}
    assert Row.invalid?(row)
    refute Row.invalid?(Map.put(row, "評価", 3))
    refute Row.invalid?(%{})
  end
end
