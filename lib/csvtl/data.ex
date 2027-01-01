defmodule Csvtl.Data do
  @moduledoc false

  def result(definition, rows) do
    data = Map.put(definition, :rows, rows)
    if Enum.any?(rows, &Csvtl.Row.invalid?/1), do: {:invalid, data}, else: {:ok, data}
  end
end
