defmodule Csvtl do
  @moduledoc """
  CSVを別の形式のCSVに変換するためのDSLです。

  モジュール内で `import Csvtl` し、`header` と `transform` を宣言します。
  各宣言は同名の引数なしの関数になります。例えば、`Card` で宣言した
  `rakuten_normalize` は `Csvtl.convert(csv, Card.rakuten_normalize())`
  で実行できます。
  """

  alias Csvtl.Types
  alias NimbleCSV.RFC4180, as: CSV

  @doc "列名と型を宣言順に保持するヘッダーを定義します。"
  defmacro header({name, _, context}, do: body) when is_atom(context) do
    columns =
      Enum.map(statements(body), fn
        {type, _, [label]} when type in [:text, :integer, :date] and is_binary(label) ->
          {label, type}

        other ->
          raise ArgumentError, "invalid header column: #{Macro.to_string(other)}"
      end)

    quote do
      def unquote(name)(), do: unquote(columns)
    end
  end

  @doc "入力と出力のヘッダーと、各出力列の値を求める規則を定義します。"
  defmacro transform({name, _, context}, do: body) when is_atom(context) do
    [{:from, _, [{source, _, _}]}, {:to, _, [{target, _, _}]} | rules] = statements(body)
    resolvers = Enum.map(rules, &resolver/1)

    quote do
      def unquote(name)() do
        %{from: unquote(source)(), to: unquote(target)(), resolvers: unquote(resolvers)}
      end
    end
  end

  defp statements({:__block__, _, items}), do: items
  defp statements(item), do: [item]

  defp resolver({:resolve, _, [label, [do: clauses]]}) do
    {label, {:fn, [], clauses}}
  end

  defp resolver({:resolve, _, [label, accessor]}), do: {label, accessor}

  defp resolver({:resolve, _, [label, accessor, [do: clauses]]}) do
    function = {:fn, [], clauses}

    {label,
     quote do
       fn row -> unquote(function).(unquote(accessor).(row)) end
     end}
  end

  @doc "入力行から指定した列の値を取得する関数を返します。"
  def column(name), do: fn row -> Map.fetch!(row, name) end

  @doc "型変換済みの入力行を受け取り、出力列名をキーとするマップを返します。"
  def transform_row(row, transform) do
    Map.new(transform.resolvers, fn {label, resolve} -> {label, resolve.(row)} end)
  end

  @doc """
  ヘッダー付きのCSV文字列を変換し、出力ヘッダーの宣言順でCSV文字列を返します。
  日付にはISO 8601形式（YYYY-MM-DD）を使います。
  """
  def convert(csv, transform) do
    [labels | rows] = CSV.parse_string(csv, skip_headers: false)
    output_labels = Enum.map(transform.to, &elem(&1, 0))

    output_rows =
      Enum.map(rows, fn fields ->
        raw = Map.new(Enum.zip(labels, fields))

        input =
          Map.new(transform.from, fn {label, type} ->
            {label, Types.parse(type, Map.fetch!(raw, label))}
          end)

        output = transform_row(input, transform)

        Enum.map(transform.to, fn {label, type} ->
          Types.format(type, Map.fetch!(output, label))
        end)
      end)

    [output_labels | output_rows] |> CSV.dump_to_iodata() |> IO.iodata_to_binary()
  end
end
