defmodule Csvtl do
  @moduledoc """
  CSVを別の形式のCSVに変換するためのDSLです。

  モジュール内で `import Csvtl` し、`csv` と `transformation` を宣言します。
  各宣言は同名の引数なしの関数になります。例えば、`Card` で宣言した
  `rakuten_normalize` は `Csvtl.transform(csv, Card.rakuten_normalize())`
  で実行できます。
  """

  alias Csvtl.{InvalidValue, Record, Types}
  alias NimbleCSV.RFC4180, as: CSV

  @doc "CSVの列名と型を順番に定義します。入力時のヘッダー位置は先頭の `options` 内で `header_line` を使って指定できます。"
  defmacro csv({name, _, context}, do: body) when is_atom(context) do
    {blocks, declarations} =
      Enum.split_while(statements(body), &match?({:options, _, [[do: _]]}, &1))

    options = Keyword.validate!(csv_options(blocks), [:header_line])
    line = Keyword.get(options, :header_line, 1)

    unless is_integer(line) and line > 0 do
      raise ArgumentError, "header_line must be a positive integer, got: #{inspect(line)}"
    end

    schema =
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

    quote do
      def unquote(name)(), do: unquote(Macro.escape(%{options: options, schema: schema}))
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
       fn record -> unquote(function).(unquote(accessor).(record)) end
     end}
  end

  @doc "入力行から指定した列の値を取得する関数を返します。"
  def column(name), do: fn record -> Map.fetch!(record, name) end

  @doc "出力値を明示します。通常の値を成功結果に包み、既存の Result はそのまま返します。"
  def outcome(value), do: wrap(value)

  defp wrap({:ok, _} = result), do: result
  defp wrap({:error, _} = result), do: result
  defp wrap(value), do: {:ok, value}

  @doc """
  CSV定義に従って読み取り、全セルが有効なら `{:ok, data}`、不正値があれば
  `{:invalid, data}`、表を作れない場合は `{:error, reason}` を返します。
  `data.schema` は宣言順の列定義、`data.records` は入力順の行マップのリストです。各列に型変換済みの値または
  `%Csvtl.InvalidValue{}` が入り、`Csvtl.Record.invalid?/1` で不正値の有無を判定できます。
  レコードのフィールド数がヘッダーの列数と異なる場合は `{:error, {:wrong_field_count, 明細番号}}` を返します。
  """
  defdelegate parse(text, definition), to: Csvtl.Parser

  @doc """
  CSVデータまたは文字列を変換し、同じ形式で `{:ok, value}` を返します。
  不正値が残る場合は文字列入力でも `{:invalid, converted_data}` を返します。
  変換全体を実行できない場合は `{:error, reason}` を返します。
  """
  def transform(text, rule) when is_binary(text) do
    with {status, data} when status in [:ok, :invalid] <- parse(text, rule.from),
         {:ok, converted} <- transform(data, rule) do
      unparse(converted)
    end
  end

  def transform(%{schema: schema, records: records}, rule) do
    resolvers = Map.new(rule.resolvers)

    missing =
      for column <- rule.to.schema, not Map.has_key?(resolvers, column.name), do: column.name

    cond do
      schema != rule.from.schema ->
        {:error, :incompatible_schema}

      missing != [] ->
        {:error, {:missing_resolvers, missing}}

      true ->
        converted =
          map_records(records, rule.to.schema, fn record, column ->
            resolve = Map.fetch!(resolvers, column.name)

            case wrap(resolve.(record)) do
              {:ok, value} -> InvalidValue.from_result(Types.validate(column, value), value)
              {:error, reason} -> %InvalidValue{reason: reason}
            end
          end)

        Csvtl.Data.result(rule.to, converted)
    end
  end

  defp map_records(records, schema, evaluate) do
    Enum.map(records, fn record ->
      if Record.invalid?(record) do
        record
      else
        Map.new(schema, fn column -> {column.name, evaluate.(record, column)} end)
      end
    end)
  end

  @doc """
  列の宣言順と書式で `{:ok, text}` を返します。レコードエラーがある場合は
  `{:error, {:record_errors, errors}}` を返し、明細番号は1から数えます。
  """
  def unparse(%{schema: schema, records: records}) do
    column_names = Enum.map(schema, & &1.name)

    formatted =
      map_records(records, schema, fn record, column ->
        value = Map.get(record, column.name)
        InvalidValue.from_result(Types.format(column, value), value)
      end)

    errors =
      for {record, index} <- Enum.with_index(formatted, 1),
          Record.invalid?(record),
          do: {index, record}

    if errors == [] do
      fields = for record <- formatted, do: Enum.map(column_names, &Map.fetch!(record, &1))
      {:ok, [column_names | fields] |> CSV.dump_to_iodata() |> IO.iodata_to_binary()}
    else
      {:error, {:record_errors, errors}}
    end
  end
end
