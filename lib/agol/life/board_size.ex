defmodule Agol.Life.BoardSize do
  @moduledoc """
  Works out how many cells fit into a browser window (backlog #001).

  The screensaver uses the viewer's whole window: as many `cell_size` px cells
  as fit, clamped to `min_*` / `max_*` from the `:board` config. Without a
  window size the configured `width` x `height` is used.
  """

  @type size :: {pos_integer(), pos_integer()}

  @doc """
  Fits a board into `viewport` (a map with `"width"` and `"height"` in px).

      iex> Agol.Life.BoardSize.fit(%{"width" => 1920, "height" => 950}, cell_size: 20, min_width: 40, min_height: 20, max_width: 400, max_height: 250)
      {96, 47}

  Width and height may be numbers or strings: LiveView connect params arrive
  as strings (`"1920"`), pushed events as numbers.
  """
  @spec fit(map() | nil, keyword()) :: size()
  def fit(viewport, config) do
    with %{"width" => width, "height" => height} <- viewport,
         {:ok, width} <- to_number(width),
         {:ok, height} <- to_number(height) do
      cell = Keyword.fetch!(config, :cell_size)

      {clamp(floor(width / cell), config[:min_width], config[:max_width]),
       clamp(floor(height / cell), config[:min_height], config[:max_height])}
    else
      _ -> {Keyword.fetch!(config, :width), Keyword.fetch!(config, :height)}
    end
  end

  defp to_number(value) when is_number(value), do: {:ok, value}

  defp to_number(value) when is_binary(value) do
    case Float.parse(value) do
      {number, ""} -> {:ok, number}
      _ -> :error
    end
  end

  defp to_number(_value), do: :error

  defp clamp(value, min, max), do: value |> max(min) |> min(max)
end
