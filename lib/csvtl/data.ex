defmodule Csvtl.Data do
  @moduledoc false

  def result(definition, records) do
    data = Map.put(definition, :records, records)
    if Enum.any?(records, &Csvtl.Record.invalid?/1), do: {:invalid, data}, else: {:ok, data}
  end
end
