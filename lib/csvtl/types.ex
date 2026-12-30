defmodule Csvtl.Types do
  @moduledoc false

  @default_date_format "yyyy/mm/dd"
  @separators %{"yyyy-mm-dd" => ?-, "yyyy/mm/dd" => ?/}

  def definition!(name, type, rules) do
    %{name: name, type: type, rules: rules!(type, rules)}
  end

  defp date_format(rules), do: Keyword.get(rules, :format, @default_date_format)

  defp rules!(:text, []), do: []

  defp rules!(:date, rules) do
    Keyword.validate!(rules, [:format])
    format = date_format(rules)

    unless Map.has_key?(@separators, format) do
      raise ArgumentError,
            "unsupported date format: #{inspect(format)} (expected yyyy-mm-dd or yyyy/mm/dd)"
    end

    rules
  end

  defp rules!(:integer, rules) do
    bounds =
      rules
      |> Keyword.validate!([:min, :max])
      |> Enum.map(fn
        {key, n} when is_integer(n) -> {key, n}
        {key, {:-, _, [n]}} when is_integer(n) -> {key, -n}
        {key, _} -> raise ArgumentError, "#{key} must be an integer literal"
      end)

    if Keyword.has_key?(bounds, :min) and Keyword.has_key?(bounds, :max) and
         bounds[:min] > bounds[:max] do
      raise ArgumentError, "min must not exceed max"
    end

    bounds
  end

  def parse(%{type: :text}, value), do: {:ok, value}

  def parse(%{type: :integer} = column, value) do
    case Integer.parse(value) do
      {number, ""} -> validate(column, number)
      _ -> {:error, :invalid_integer}
    end
  end

  def parse(%{type: :date, rules: rules}, value) do
    separator = Map.fetch!(@separators, date_format(rules))

    case value do
      <<year::binary-size(4), ^separator, month::binary-size(2), ^separator, day::binary-size(2)>> ->
        Date.from_iso8601(year <> "-" <> month <> "-" <> day)

      _ ->
        {:error, :invalid_format}
    end
  end

  def validate(%{type: :text}, value) when is_binary(value), do: {:ok, value}

  def validate(%{type: :integer, rules: rules}, value) when is_integer(value) do
    cond do
      is_integer(rules[:min]) and value < rules[:min] -> {:error, :below_min}
      is_integer(rules[:max]) and value > rules[:max] -> {:error, :above_max}
      true -> {:ok, value}
    end
  end

  def validate(%{type: :date}, %Date{calendar: Calendar.ISO, year: year} = value)
      when year in 0..9999,
      do: {:ok, value}

  def validate(%{type: type}, _), do: {:error, {:expected, type}}

  def format(column, value) do
    with {:ok, value} <- validate(column, value) do
      {:ok, encode(column, value)}
    end
  end

  defp encode(%{type: :text}, value), do: value
  defp encode(%{type: :integer}, value), do: Integer.to_string(value)

  defp encode(%{type: :date, rules: rules}, date) do
    separator = Map.fetch!(@separators, date_format(rules))
    String.replace(Date.to_iso8601(date), "-", <<separator>>)
  end
end
