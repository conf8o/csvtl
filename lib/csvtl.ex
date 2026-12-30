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

    options = csv_options(blocks)
    header_line = header_line!(options)

    columns =
      Enum.map(declarations, fn
        {:options, _, [[do: _]]} ->
          raise ArgumentError, "options block must precede all CSV columns"

        {type, _, [label]} when type in [:text, :integer, :date] and is_binary(label) ->
          Types.definition!(label, type, [])

        {type, _, [label, rules]}
        when type in [:integer, :date] and is_binary(label) and is_list(rules) ->
          Types.definition!(label, type, rules)

        other ->
          raise ArgumentError, "invalid CSV column: #{Macro.to_string(other)}"
      end)

    definition = %{options: options, columns: columns}

    quote do
      def unquote(name)(), do: unquote(Macro.escape(definition))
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

  @doc "出力値を明示します。通常の値を成功結果に包み、既存の Result はそのまま返します。"
  def outcome(value), do: wrap(value)

  defp wrap({:ok, _} = result), do: result
  defp wrap({:error, _} = result), do: result
  defp wrap(value), do: {:ok, value}

  @doc "型変換済みの入力行を受け取り、出力列名をキーとするマップを返します。"
  def transform_row(row, transformation) do
    Map.new(transformation.resolvers, fn {label, resolve} ->
      case wrap(resolve.(row)) do
        {:ok, value} -> {label, value}
        {:error, reason} -> raise ArgumentError, "cannot resolve #{label}: #{inspect(reason)}"
      end
    end)
  end

  @doc """
  CSV 定義に従ってヘッダーと明細を読み取ります。
  ファイルのエラーは {:error, reason}、各行の結果は raw と result に分けて返します。
  """
  def parse(csv, definition, opts \\ []) do
    line = input_line!(definition, opts)
    Csvtl.Parser.parse(csv, definition.columns, line)
  end

  @doc """
  ヘッダー付きのCSV文字列を変換し、出力側の列の宣言順でCSV文字列を返します。
  日付は既定で yyyy/mm/dd を使います。各 date 列の format: で yyyy-mm-dd も指定できます。

  `:header_line` に入力ヘッダーの行番号を指定できます。文字列の先頭を1行目とし、
  空行や前置きの引用符内の改行も数えます。省略時は入力CSVの定義に従い、既定値は1行目です。指定行からCSVとして解析します。

  例えば、先頭4行に前置きがあるファイルは次のように変換できます。

      Csvtl.transform(csv, Card.normalize(), header_line: 5)
  """
  def transform(csv, transformation, opts \\ []) do
    columns = transformation.to.columns
    labels = Enum.map(columns, & &1.name)

    case parse(csv, transformation.from, opts) do
      {:ok, %{rows: rows}} ->
        output = Enum.map(rows, &output_row!(&1.result, transformation))
        [labels | output] |> CSV.dump_to_iodata() |> IO.iodata_to_binary()

      {:error, reason} ->
        line = input_line!(transformation.from, opts)
        raise ArgumentError, file_error(reason, line)
    end
  end

  defp output_row!({:ok, input}, transformation) do
    output = transform_row(input, transformation)

    Enum.map(transformation.to.columns, fn column ->
      Types.format_column!(column, Map.fetch!(output, column.name))
    end)
  end

  defp output_row!({:error, errors}, transformation) do
    details =
      Enum.map_join(errors, ", ", fn
        %{reason: :column_count, expected: expected, actual: actual} ->
          "expected #{expected} fields, got #{actual}"

        %{column: name, reason: :invalid_format} ->
          column = Enum.find(transformation.from.columns, &(&1.name == name))
          "#{name}: expected date in #{Types.date_format(column.rules)} format"

        %{column: name, reason: reason} ->
          "#{name}: #{reason}"
      end)

    raise ArgumentError, "invalid CSV row: #{details}"
  end

  defp file_error(:missing_header, line), do: "no CSV header at header_line #{line}"

  defp file_error({:missing_columns, names}, line),
    do: "CSV header at header_line #{line} is missing input columns: #{inspect(names)}"

  defp file_error(reason, line), do: "invalid CSV at header_line #{line}: #{inspect(reason)}"

  defp input_line!(definition, opts), do: header_line!(opts, header_line!(definition.options))

  defp header_line!(opts, default \\ 1) do
    [header_line: header_line] = Keyword.validate!(opts, header_line: default)

    unless is_integer(header_line) and header_line > 0 do
      raise ArgumentError, "header_line must be a positive integer, got: #{inspect(header_line)}"
    end

    header_line
  end
end
