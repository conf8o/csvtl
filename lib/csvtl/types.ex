defmodule Csvtl.Types do
  @moduledoc false

  @default_date_format "yyyy/mm/dd"
  @separators %{"yyyy-mm-dd" => ?-, "yyyy/mm/dd" => ?/}

  def date_type!(format) when is_map_key(@separators, format), do: {:date, format}

  def date_type!(format) do
    raise ArgumentError,
          "unsupported date format: #{inspect(format)} (expected yyyy-mm-dd or yyyy/mm/dd)"
  end

  def parse(:text, value), do: value
  def parse(:integer, value), do: String.to_integer(value)
  def parse(:date, value), do: parse({:date, @default_date_format}, value)

  def parse({:date, format}, value) do
    separator = Map.fetch!(@separators, format)

    case value do
      <<year::binary-size(4), ^separator, month::binary-size(2), ^separator, day::binary-size(2)>> ->
        Date.from_iso8601!(year <> "-" <> month <> "-" <> day)

      _ ->
        raise ArgumentError, "expected date in #{format} format"
    end
  end

  def format(:text, value) when is_binary(value), do: value
  def format(:integer, value), do: Integer.to_string(value)
  def format(:date, value), do: format({:date, @default_date_format}, value)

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
