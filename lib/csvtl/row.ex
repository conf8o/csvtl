defmodule Csvtl.Row do
  @moduledoc false

  def collect(columns, evaluate) do
    results = Enum.map(columns, &{&1.name, evaluate.(&1)})
    errors = for {name, {:error, error}} <- results, into: %{}, do: {name, error}

    if map_size(errors) == 0 do
      {:ok, for({name, {:ok, value}} <- results, into: %{}, do: {name, value})}
    else
      {:error, errors}
    end
  end
end
