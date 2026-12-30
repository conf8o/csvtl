defmodule Csvtl.Types do
  @moduledoc false

  @default_date_format "yyyy/mm/dd"
  @separators %{"yyyy-mm-dd" => ?-, "yyyy/mm/dd" => ?/}

  def definition!(name, type, rules) do
    %{name: name, type: type, rules: rules!(type, rules)}
  end

  def date_format(rules), do: Keyword.get(rules, :format, @default_date_format)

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

  def parse(type, value) do
    case parse(type, value, rules!(type, [])) do
      {:ok, parsed} -> parsed
      {:error, reason} -> raise ArgumentError, inspect(reason)
    end
  end

  def parse(:text, value, []), do: {:ok, value}

  def parse(:integer, value, rules) do
    case Integer.parse(value) do
      {n, ""} -> check_bounds(n, rules)
      _ -> {:error, :invalid_integer}
    end
  end

  def parse(:date, value, rules) do
    format = date_format(rules)
    separator = Map.fetch!(@separators, format)

    case value do
      <<year::binary-size(4), ^separator, month::binary-size(2), ^separator, day::binary-size(2)>> ->
        Date.from_iso8601(year <> "-" <> month <> "-" <> day)

      _ ->
        {:error, :invalid_format}
    end
  end

  defp check_bounds(n, rules) do
    cond do
      not is_integer(n) -> {:error, :invalid_integer}
      is_integer(rules[:min]) and n < rules[:min] -> {:error, :below_min}
      is_integer(rules[:max]) and n > rules[:max] -> {:error, :above_max}
      true -> {:ok, n}
    end
  end

  def format_column!(%{type: :integer, name: name, rules: rules}, value) do
    case check_bounds(value, rules) do
      {:ok, n} -> format(:integer, n)
      {:error, reason} -> raise ArgumentError, "cannot format #{name}: #{reason}"
    end
  end

  def format_column!(%{type: :date, rules: rules}, value),
    do: format({:date, date_format(rules)}, value)

  def format_column!(%{type: :text}, value), do: format(:text, value)

  def format(:text, value) when is_binary(value), do: value
  def format(:integer, value), do: Integer.to_string(value)
  def format(:date, value), do: format({:date, date_format([])}, value)

  def format({:date, format}, %Date{calendar: Calendar.ISO, year: year} = date)
      when year in 0..9999 do
    iso = Date.to_iso8601(date)

    case format do
      "yyyy-mm-dd" -> iso
      "yyyy/mm/dd" -> String.replace(iso, "-", "/")
    end
  end

  def format({:date, _format}, _value), do: raise(ArgumentError, "invalid date")
end
