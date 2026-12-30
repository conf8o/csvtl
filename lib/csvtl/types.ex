defmodule Csvtl.Types do
  @moduledoc false

  @separators %{"yyyy-mm-dd" => ?-, "yyyy/mm/dd" => ?/}

  def column(name, :date), do: date_column!(name, "yyyy/mm/dd")
  def column(name, type), do: %{name: name, type: type, rules: []}

  def date_column!(name, format) when is_map_key(@separators, format) do
    %{name: name, type: :date, rules: [format: format]}
  end

  def date_column!(_name, format) do
    raise ArgumentError,
          "unsupported date format: #{inspect(format)} (expected yyyy-mm-dd or yyyy/mm/dd)"
  end

  def parse(%{type: :text}, value), do: {:ok, value}

  def parse(%{type: :integer}, value) do
    case Integer.parse(value) do
      {number, ""} -> {:ok, number}
      _ -> {:error, :invalid_integer}
    end
  end

  def parse(%{type: :date, rules: rules}, value) do
    separator = Map.fetch!(@separators, rules[:format])

    with <<year::binary-size(4), ^separator, month::binary-size(2), ^separator,
           day::binary-size(2)>> <- value,
         {:ok, date} <- Date.from_iso8601(year <> "-" <> month <> "-" <> day) do
      {:ok, date}
    else
      _ -> {:error, :invalid_date}
    end
  end

  def validate(:text, value) when is_binary(value), do: {:ok, value}
  def validate(:integer, value) when is_integer(value), do: {:ok, value}

  def validate(:date, %Date{calendar: Calendar.ISO, year: year} = value) when year in 0..9999,
    do: {:ok, value}

  def validate(type, _), do: {:error, {:expected, type}}

  def format(column, value) do
    with {:ok, value} <- validate(column.type, value) do
      {:ok, encode(column, value)}
    end
  end

  defp encode(%{type: :text}, value), do: value
  defp encode(%{type: :integer}, value), do: Integer.to_string(value)

  defp encode(%{type: :date, rules: rules}, date) do
    separator = Map.fetch!(@separators, rules[:format])
    String.replace(Date.to_iso8601(date), "-", <<separator>>)
  end
end
