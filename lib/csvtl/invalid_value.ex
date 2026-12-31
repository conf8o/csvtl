defmodule Csvtl.InvalidValue do
  @moduledoc """
  セルの不正値。raw はパース前の文字列または検証前の値です。
  変換規則が値を返さず失敗した場合は nil です。
  """
  @enforce_keys [:reason]
  defstruct [:reason, :raw]

  @doc false
  def from_result({:ok, value}, _raw), do: value
  def from_result({:error, reason}, raw), do: %__MODULE__{reason: reason, raw: raw}
end
