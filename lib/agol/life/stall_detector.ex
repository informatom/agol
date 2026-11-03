defmodule Agol.Life.StallDetector do
  @moduledoc """
  Detects when a board has stalled (backlog #014). A board counts as stalled when:

    1. `:empty` – no live cells.
    2. `{:repeat, period}` – it matches one of the last `history_size` boards.
    3. `:flat_population` – over the last `flat_window` boards the live-cell
       count stays within `flat_tolerance`: `(max - min) / max <= flat_tolerance`.

  Feed it every board, starting with the first one, via `check/2`.
  """

  alias Agol.Life.Board

  defstruct history_size: 30, flat_window: 200, flat_tolerance: 0.03, hashes: [], counts: []

  @type reason :: :empty | {:repeat, pos_integer()} | :flat_population
  @type t :: %__MODULE__{}

  @spec new(keyword()) :: t()
  def new(opts \\ []),
    do: struct!(__MODULE__, Keyword.take(opts, [:history_size, :flat_window, :flat_tolerance]))

  @spec check(t(), Board.t()) :: {:ok, t()} | {:stalled, reason(), t()}
  def check(%__MODULE__{} = detector, %Board{} = board) do
    count = Board.live_count(board)
    hash = Board.hash(board)
    period = Enum.find_index(detector.hashes, &(&1 == hash))

    detector = %{
      detector
      | hashes: Enum.take([hash | detector.hashes], detector.history_size),
        counts: Enum.take([count | detector.counts], detector.flat_window)
    }

    cond do
      count == 0 -> {:stalled, :empty, detector}
      period != nil -> {:stalled, {:repeat, period + 1}, detector}
      flat?(detector) -> {:stalled, :flat_population, detector}
      true -> {:ok, detector}
    end
  end

  defp flat?(%{counts: counts, flat_window: window, flat_tolerance: tolerance}) do
    length(counts) == window and
      Enum.max(counts) - Enum.min(counts) <= tolerance * Enum.max(counts)
  end
end
