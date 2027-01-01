defmodule Csvtl.RecordTest do
  use ExUnit.Case, async: true
  alias Csvtl.{InvalidValue, Record}

  test "不正値を修正すると行の判定も変わる" do
    record = %{"日付" => ~D[2026-01-01], "評価" => %InvalidValue{raw: "x", reason: :invalid_integer}}
    assert Record.invalid?(record)
    refute Record.invalid?(Map.put(record, "評価", 3))
    refute Record.invalid?(%{})
  end
end
