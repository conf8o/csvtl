defmodule Csvtl.TypesTest do
  use ExUnit.Case, async: true
  alias Csvtl.Types

  test "converts each declared type in both directions" do
    for {type, raw, value} <- [
          {:text, "001", "001"},
          {:integer, "-50", -50},
          {:date, "2026/12/25", ~D[2026-12-25]}
        ] do
      column = Types.definition!("値", type, [])
      assert Types.parse(column, raw) === {:ok, value}
      assert Types.format(column, value) == {:ok, raw}
    end
  end
end
