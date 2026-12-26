defmodule Csvtl.Types do
  @moduledoc false

  def parse(:text, value), do: value
  def parse(:integer, value), do: String.to_integer(value)
  def parse(:date, value), do: Date.from_iso8601!(value)

  def format(:text, value) when is_binary(value), do: value
  def format(:integer, value), do: Integer.to_string(value)
  def format(:date, value), do: Date.to_iso8601(value)
end
