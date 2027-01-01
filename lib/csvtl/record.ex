defmodule Csvtl.Record do
  @moduledoc "列名と値を対応付けたレコードを扱います。"

  @doc "レコードに `Csvtl.InvalidValue` が1つでも含まれる場合に true を返します。"
  def invalid?(record) do
    Enum.any?(record, fn {_, value} -> match?(%Csvtl.InvalidValue{}, value) end)
  end
end
