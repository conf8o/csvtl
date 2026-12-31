defmodule Csvtl.Row do
  @moduledoc "列名と値を対応付けた行を扱います。"

  @doc "行に `Csvtl.InvalidValue` が1つでも含まれる場合に true を返します。"
  def invalid?(row) do
    Enum.any?(row, fn {_, value} -> match?(%Csvtl.InvalidValue{}, value) end)
  end
end
