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

    options = Keyword.validate!(csv_options(blocks), header_line: 1)
    line = options[:header_line]

    unless is_integer(line) and line > 0 do
      raise ArgumentError, "header_line must be a positive integer, got: #{inspect(line)}"
    end

    columns =
      Enum.map(declarations, fn
        {:options, _, [[do: _]]} ->
          raise ArgumentError, "options block must precede all CSV columns"

        {:date, _, [label, [format: format]]} when is_binary(label) ->
          Types.date_column!(label, format)

        {type, _, [label]} when type in [:text, :integer, :date] and is_binary(label) ->
          Types.column(label, type)

        other ->
          raise ArgumentError, "invalid CSV column: #{Macro.to_string(other)}"
      end)

    quote do
      def unquote(name)(), do: unquote(Macro.escape(%{options: options, columns: columns}))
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

  @doc """
  CSV定義に従い、表を読めたら `{:ok, data}`、読めない場合は `{:error, reason}` を返します。
  `data.rows` には入力順に `{:ok, row}` または `{:error, errors}` が入ります。
  """
  def parse(text, %{options: options, columns: columns} = definition) do
    line = options[:header_line]
    table = text |> String.split("\n", parts: line) |> Enum.at(line - 1, "")

    case CSV.parse_string(table, skip_headers: false) do
      [] ->
        {:error, {:missing_header, line}}

      [labels | records] ->
        with :ok <- check_header(labels, columns) do
          rows = Enum.map(records, &parse_row(&1, labels, columns))
          {:ok, Map.put(definition, :rows, rows)}
        end
    end
  rescue
    NimbleCSV.ParseError -> {:error, :invalid_csv}
  end

  defp check_header(labels, columns) do
    counts = Enum.frequencies(labels)
    missing = for %{name: name} <- columns, not Map.has_key?(counts, name), do: name
    duplicates = for %{name: name} <- columns, Map.get(counts, name, 0) > 1, do: name

    cond do
      missing != [] -> {:error, {:missing_columns, missing}}
      duplicates != [] -> {:error, {:duplicate_columns, duplicates}}
      true -> :ok
    end
  end

  defp parse_row(fields, labels, _) when length(fields) != length(labels),
    do: {:error, :wrong_column_count}

  defp parse_row(fields, labels, columns) do
    values = Map.new(Enum.zip(labels, fields))

    collect_row(columns, fn column ->
      raw = Map.fetch!(values, column.name)

      case Types.parse(column, raw) do
        {:ok, _} = success -> success
        {:error, reason} -> {:error, %{reason: reason, raw: raw}}
      end
    end)
  end

  @doc """
  CSVデータまたは文字列を変換し、同じ形式で `{:ok, value}` を返します。
  行エラーはデータに残し、文字列への書き出し時には `{:error, reason}` を返します。
  """
  def transform(text, rule) when is_binary(text) do
    with {:ok, data} <- parse(text, rule.from),
         {:ok, converted} <- transform(data, rule) do
      unparse(converted)
    end
  end

  def transform(%{columns: columns, rows: rows}, rule) do
    resolvers = Map.new(rule.resolvers)

    missing =
      for column <- rule.to.columns, not Map.has_key?(resolvers, column.name), do: column.name

    cond do
      columns != rule.from.columns ->
        {:error, :incompatible_columns}

      missing != [] ->
        {:error, {:missing_resolvers, missing}}

      true ->
        converted =
          map_rows(rows, rule.to.columns, fn row, column ->
            resolve = Map.fetch!(resolvers, column.name)

            with {:ok, value} <- wrap(resolve.(row)) do
              Types.validate(column.type, value)
            end
          end)

        {:ok, Map.put(rule.to, :rows, converted)}
    end
  end

  defp map_rows(rows, columns, evaluate) do
    Enum.map(rows, fn
      {:error, _} = error ->
        error

      {:ok, row} ->
        collect_row(columns, fn column ->
          case evaluate.(row, column) do
            {:ok, _} = success -> success
            {:error, reason} -> {:error, %{reason: reason}}
          end
        end)
    end)
  end

  defp collect_row(columns, evaluate) do
    results = Enum.map(columns, &{&1.name, evaluate.(&1)})
    errors = for {name, {:error, error}} <- results, into: %{}, do: {name, error}

    if map_size(errors) == 0 do
      {:ok, for({name, {:ok, value}} <- results, into: %{}, do: {name, value})}
    else
      {:error, errors}
    end
  end

  @doc """
  列の宣言順と書式で `{:ok, text}` を返します。行エラーがある場合は
  `{:error, {:row_errors, errors}}` を返し、明細番号は1から数えます。
  """
  def unparse(%{columns: columns, rows: rows}) do
    labels = Enum.map(columns, & &1.name)

    formatted =
      map_rows(rows, columns, fn row, column ->
        Types.format(column, Map.get(row, column.name))
      end)

    errors = for {{:error, error}, index} <- Enum.with_index(formatted, 1), do: {index, error}

    if errors == [] do
      records = for {:ok, row} <- formatted, do: Enum.map(labels, &Map.fetch!(row, &1))
      {:ok, [labels | records] |> CSV.dump_to_iodata() |> IO.iodata_to_binary()}
    else
      {:error, {:row_errors, errors}}
    end
  end
end
