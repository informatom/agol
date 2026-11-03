defmodule Agol.Life.RLE do
  @moduledoc """
  Parser for the RLE pattern format (https://conwaylife.com/wiki/Run_Length_Encoded).

      #N Glider
      x = 3, y = 3, rule = B3/S23
      bob$2bo$3o!

  `b` is a dead cell, `o` (or any other letter) a live cell, `$` ends a row,
  `!` ends the pattern. A number in front repeats the next item.
  """

  @enforce_keys [:width, :height, :cells]
  defstruct name: nil, comments: [], rule: nil, width: nil, height: nil, cells: []

  @type t :: %__MODULE__{
          name: String.t() | nil,
          comments: [String.t()],
          rule: String.t() | nil,
          width: non_neg_integer(),
          height: non_neg_integer(),
          cells: [{non_neg_integer(), non_neg_integer()}]
        }

  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(text) when is_binary(text) do
    {comment_lines, rest} =
      text
      |> String.split(~r/\R/)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))
      |> Enum.split_with(&String.starts_with?(&1, "#"))

    with [header | body] <- rest,
         {:ok, width, height, rule} <- parse_header(header),
         {:ok, cells} <- parse_body(Enum.join(body)) do
      {:ok,
       %__MODULE__{
         name: comment_value(comment_lines, "#N"),
         comments: comments(comment_lines),
         rule: rule,
         width: width,
         height: height,
         cells: cells
       }}
    else
      [] -> {:error, "missing header line"}
      {:error, _} = error -> error
    end
  end

  @spec parse!(String.t()) :: t()
  def parse!(text) do
    case parse(text) do
      {:ok, rle} -> rle
      {:error, reason} -> raise ArgumentError, "invalid RLE: #{reason}"
    end
  end

  defp parse_header(line) do
    fields =
      line
      |> String.split(",")
      |> Map.new(fn field ->
        case String.split(field, "=", parts: 2) do
          [k, v] -> {String.trim(k), String.trim(v)}
          [k] -> {String.trim(k), nil}
        end
      end)

    with {width, ""} <- Integer.parse(fields["x"] || ""),
         {height, ""} <- Integer.parse(fields["y"] || "") do
      {:ok, width, height, fields["rule"]}
    else
      _ -> {:error, "invalid header: #{line}"}
    end
  end

  defp parse_body(body) do
    body
    |> String.replace(~r/\s/, "")
    |> parse_items(nil, 0, 0, [])
  end

  # Walks the body, tracking an optional repeat count and the current x/y.
  defp parse_items(<<>>, _count, _x, _y, _acc), do: {:error, "missing '!' at end of pattern"}
  defp parse_items("!" <> _, _count, _x, _y, acc), do: {:ok, Enum.reverse(acc)}

  defp parse_items(<<d, rest::binary>>, count, x, y, acc) when d in ?0..?9 do
    parse_items(rest, (count || 0) * 10 + (d - ?0), x, y, acc)
  end

  defp parse_items("$" <> rest, count, _x, y, acc),
    do: parse_items(rest, nil, 0, y + (count || 1), acc)

  defp parse_items("b" <> rest, count, x, y, acc),
    do: parse_items(rest, nil, x + (count || 1), y, acc)

  defp parse_items(<<c, rest::binary>>, count, x, y, acc) when c in ?a..?z or c in ?A..?Z do
    n = count || 1
    cells = for i <- (n - 1)..0//-1, do: {x + i, y}
    parse_items(rest, nil, x + n, y, cells ++ acc)
  end

  defp parse_items(<<c::utf8, _::binary>>, _count, _x, _y, _acc),
    do: {:error, "unexpected character #{inspect(<<c::utf8>>)}"}

  defp comment_value(lines, tag) do
    Enum.find_value(lines, fn line ->
      if String.starts_with?(line, tag),
        do: line |> String.replace_prefix(tag, "") |> String.trim()
    end)
  end

  defp comments(lines) do
    for line <- lines, String.starts_with?(line, "#C") or String.starts_with?(line, "#c") do
      line |> String.slice(2..-1//1) |> String.trim()
    end
  end
end
