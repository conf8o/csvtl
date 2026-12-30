defmodule Csvtl.Parser do
  @moduledoc false
  alias NimbleCSV.RFC4180, as: CSV
  alias Csvtl.Types

  def parse(csv, columns, line) do
    data =
      csv
      |> String.split("\n", parts: line)
      |> Enum.at(line - 1, "")
      |> String.replace_prefix("\uFEFF", "")

    with true <- String.valid?(data),
         [headers | records] <- CSV.parse_string(data, skip_headers: false),
         :ok <- validate_headers(headers, columns) do
      rows =
        Enum.map(records, fn raw ->
          %{raw: raw, result: parse_row(raw, headers, columns)}
        end)

      {:ok, %{headers: headers, rows: rows}}
    else
      false -> {:error, :invalid_encoding}
      [] -> {:error, :missing_header}
      {:error, _} = error -> error
    end
  rescue
    NimbleCSV.ParseError -> {:error, :invalid_csv}
  end

  defp validate_headers(headers, columns) do
    counts = Enum.frequencies(headers)
    missing = for %{name: name} <- columns, not Map.has_key?(counts, name), do: name
    duplicates = for %{name: name} <- columns, Map.get(counts, name, 0) > 1, do: name

    cond do
      missing != [] -> {:error, {:missing_columns, missing}}
      duplicates != [] -> {:error, {:duplicate_columns, duplicates}}
      true -> :ok
    end
  end

  defp parse_row(raw, headers, _) when length(raw) != length(headers) do
    {:error, [%{reason: :column_count, expected: length(headers), actual: length(raw)}]}
  end

  defp parse_row(raw, headers, columns) do
    fields = Map.new(Enum.zip(headers, raw))

    results =
      Enum.map(columns, fn column ->
        {column.name, Types.parse(column.type, Map.fetch!(fields, column.name), column.rules)}
      end)

    errors = for {name, {:error, reason}} <- results, do: %{column: name, reason: reason}

    case errors do
      [] -> {:ok, Map.new(results, fn {name, {:ok, value}} -> {name, value} end)}
      errors -> {:error, errors}
    end
  end
end
