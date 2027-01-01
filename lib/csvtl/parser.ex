defmodule Csvtl.Parser do
  @moduledoc false
  alias NimbleCSV.RFC4180, as: CSV
  alias Csvtl.{InvalidValue, Types}

  def parse(csv, %{options: options, schema: schema} = definition) do
    line = Keyword.get(options, :header_line, 1)

    data =
      csv
      |> String.split("\n", parts: line)
      |> Enum.at(line - 1, "")
      |> String.replace_prefix("\uFEFF", "")

    with true <- String.valid?(data),
         [column_names | raw_records] <- CSV.parse_string(data, skip_headers: false),
         :ok <- validate_column_names(column_names, schema),
         :ok <- validate_field_count(raw_records, length(column_names)) do
      records = Enum.map(raw_records, &parse_record(&1, column_names, schema))
      Csvtl.Data.result(definition, records)
    else
      false -> {:error, :invalid_encoding}
      [] -> {:error, {:missing_header, line}}
      {:error, _} = error -> error
    end
  rescue
    NimbleCSV.ParseError -> {:error, :invalid_csv}
  end

  defp validate_column_names(column_names, schema) do
    counts = Enum.frequencies(column_names)
    missing = for %{name: name} <- schema, not Map.has_key?(counts, name), do: name
    duplicates = for %{name: name} <- schema, Map.get(counts, name, 0) > 1, do: name

    cond do
      missing != [] -> {:error, {:missing_column_names, missing}}
      duplicates != [] -> {:error, {:duplicate_column_names, duplicates}}
      true -> :ok
    end
  end

  defp validate_field_count(records, expected_count) do
    case Enum.find_index(records, &(length(&1) != expected_count)) do
      nil -> :ok
      index -> {:error, {:wrong_field_count, index + 1}}
    end
  end

  defp parse_record(fields, column_names, schema) do
    values = Map.new(Enum.zip(column_names, fields))

    Map.new(schema, fn column ->
      raw = Map.fetch!(values, column.name)
      {column.name, InvalidValue.from_result(Types.parse(column, raw), raw)}
    end)
  end
end
