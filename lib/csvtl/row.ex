defmodule Csvtl.Row do
  @moduledoc false

  def collect(columns, evaluate) do
    results = Enum.map(columns, &{&1.name, evaluate.(&1)})

    if Enum.any?(results, &match?({_, {:error, _}}, &1)) do
      {:error, Map.new(results)}
    else
      {:ok, Map.new(results, fn {name, {:ok, value}} -> {name, value} end)}
    end
  end
end
