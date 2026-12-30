defmodule Csvtl do
  @moduledoc """
  CSVを別の形式のCSVに変換するためのDSLです。

  モジュール内で `import Csvtl` し、`csv` と `transformation` を宣言します。
  各宣言は同名の引数なしの関数になります。例えば、`Card` で宣言した
  `rakuten_normalize` は `Csvtl.transform(csv, Card.rakuten_normalize())`
  で実行できます。
  """

  alias Csvtl.Types
  alias NimbleCSV.RFC4180, as: CSV

  @doc "CSVの列名と型を順番に定義します。入力時のヘッダー位置は先頭の `options` 内で `header_line` を使って指定できます。"
  defmacro csv({name, _, context}, do: body) when is_atom(context) do
    {blocks, declarations} =
      Enum.split_while(statements(body), &match?({:options, _, [[do: _]]}, &1))

    header_line = header_line!(csv_options(blocks), 1)

    columns =
      Enum.map(declarations, fn
        {:options, _, [[do: _]]} ->
          raise ArgumentError, "options block must precede all CSV columns"

        {:date, _, [label, [format: format]]} when is_binary(label) ->
          {label, Types.date_type!(format)}

        {type, _, [label]} when type in [:text, :integer, :date] and is_binary(label) ->
          {label, type}

        other ->
          raise ArgumentError, "invalid CSV column: #{Macro.to_string(other)}"
      end)

    quote do
      def unquote(name)(), do: unquote(columns)
      def unquote(name)(:header_line), do: unquote(header_line)
    end
  end

  @doc "入出力のCSV定義と、各出力列の値を求める規則を定義します。"
  defmacro transformation({name, _, context}, do: body) when is_atom(context) do
    [{:from, _, [{source, _, _}]}, {:to, _, [{target, _, _}]} | rules] = statements(body)
    resolvers = Enum.map(rules, &resolver/1)

    quote do
      def unquote(name)() do
        %{
          header_line: unquote(source)(:header_line),
          from: unquote(source)(),
          to: unquote(target)(),
          resolvers: unquote(resolvers)
        }
      end
    end
  end

  defp csv_options([]), do: []

  defp csv_options([{:options, _, [[do: body]]}]) do
    Enum.map(statements(body), fn
      {key, _, [value]} when is_atom(key) -> {key, value}
      other -> raise ArgumentError, "invalid CSV option: #{Macro.to_string(other)}"
    end)
  end

  defp csv_options(_), do: raise(ArgumentError, "only one options block is allowed per CSV")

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

  @doc "値を成功結果に包みます。return value は {:ok, value} を返します。"
  def return(value), do: {:ok, value}

  @doc "Date を yyyy-mm-dd または yyyy/mm/dd の文字列に変換し、結果を返します。"
  defdelegate format_date(date, format), to: Types

  @doc "型変換済みの入力行を受け取り、出力列名をキーとするマップを返します。"
  def transform_row(row, transformation) do
    Map.new(transformation.resolvers, fn {label, resolve} ->
      case resolve.(row) do
        {:ok, value} -> {label, value}
        {:error, reason} -> raise ArgumentError, "cannot resolve #{label}: #{inspect(reason)}"
        value -> {label, value}
      end
    end)
  end

  @doc """
  ヘッダー付きのCSV文字列を変換し、出力側の列の宣言順でCSV文字列を返します。
  日付は既定で yyyy-mm-dd を使います。各 date 列の format: で yyyy/mm/dd も指定できます。

  `:header_line` に入力ヘッダーの行番号を指定できます。文字列の先頭を1行目とし、
  空行や前置きの引用符内の改行も数えます。省略時は入力CSVの定義に従い、既定値は1行目です。指定行からCSVとして解析します。

  例えば、先頭4行に前置きがあるファイルは次のように変換できます。

      Csvtl.transform(csv, Card.normalize(), header_line: 5)
  """
  def transform(csv, transformation, opts \\ []) do
    header_line = header_line!(opts, Map.get(transformation, :header_line, 1))

    [labels | rows] =
      case csv |> csv_from_line(header_line) |> CSV.parse_string(skip_headers: false) do
        [] -> raise ArgumentError, "no CSV header at header_line #{header_line}"
        records -> records
      end

    missing = for {label, _type} <- transformation.from, label not in labels, do: label

    if missing != [] do
      raise ArgumentError,
            "CSV header at header_line #{header_line} is missing input columns: #{inspect(missing)}"
    end

    output_labels = Enum.map(transformation.to, &elem(&1, 0))

    output_rows =
      Enum.map(rows, fn fields ->
        raw = Map.new(Enum.zip(labels, fields))

        input =
          Map.new(transformation.from, fn {label, type} ->
            {label, Types.parse(type, Map.fetch!(raw, label))}
          end)

        output = transform_row(input, transformation)

        Enum.map(transformation.to, fn {label, type} ->
          Types.format(type, Map.fetch!(output, label))
        end)
      end)

    [output_labels | output_rows] |> CSV.dump_to_iodata() |> IO.iodata_to_binary()
  end

  defp header_line!(opts, default) do
    [header_line: header_line] = Keyword.validate!(opts, header_line: default)

    unless is_integer(header_line) and header_line > 0 do
      raise ArgumentError, "header_line must be a positive integer, got: #{inspect(header_line)}"
    end

    header_line
  end

  defp csv_from_line(csv, line) do
    csv
    |> String.split("\n", parts: line)
    |> Enum.at(line - 1, "")
  end
end
