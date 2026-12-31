defmodule Csvtl.Parser do
  @moduledoc false
  alias NimbleCSV.RFC4180, as: CSV
  alias Csvtl.{InvalidValue, Types}

  def parse(csv, %{options: options, columns: columns} = definition) do
    line = Keyword.get(options, :header_line, 1)

    data =
      csv
      |> String.split("\n", parts: line)
      |> Enum.at(line - 1, "")
      |> String.replace_prefix("\uFEFF", "")

    with true <- String.valid?(data),
         [headers | records] <- CSV.parse_string(data, skip_headers: false),
         :ok <- validate_headers(headers, columns),
         :ok <- validate_width(records, length(headers)) do
      rows = Enum.map(records, &parse_row(&1, headers, columns))
      {:ok, Map.put(definition, :rows, rows)}
    else
      false -> {:error, :invalid_encoding}
      [] -> {:error, {:missing_header, line}}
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

  defp validate_width(records, width) do
    case Enum.find_index(records, &(length(&1) != width)) do
      nil -> :ok
      index -> {:error, {:wrong_column_count, index + 1}}
    end
  end

  defp parse_row(fields, labels, columns) do
    values = Map.new(Enum.zip(labels, fields))

    Map.new(columns, fn column ->
      raw = Map.fetch!(values, column.name)
      {column.name, InvalidValue.from_result(Types.parse(column, raw), raw)}
    end)
  end
end
