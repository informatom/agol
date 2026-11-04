defmodule Agol.FiveInARow.Rules do
  @moduledoc """
  The rules of Five in a row (backlog #020), as a pure data structure.

    1. Two players take turns, one cell per turn. No Life algorithm.
    2. The starting player's first cell is placed in the middle automatically;
     then the other player moves. Player 1 starts the first game.
    3. A new cell goes on an empty cell that touches an existing cell on a side
       (above, below, left, right). Cells of both colours count.
    4. The first player with five (or more) in a row – horizontally, vertically
       or diagonally – wins.
    5. Hard edges: the board does not wrap around.
    6. No legal move left: the game is a draw.

  Players are `1` and `2`. Coordinates are `{x, y}` with `{0, 0}` top left.
  """

  @enforce_keys [:width, :height]
  defstruct [:width, :height, cells: %{}, turn: 1, status: :playing, moves: []]

  @type player :: 1 | 2
  @type coord :: {non_neg_integer(), non_neg_integer()}
  @type status :: :playing | {:won, player(), [coord()]} | :draw
  @type t :: %__MODULE__{
          width: pos_integer(),
          height: pos_integer(),
          cells: %{coord() => player()},
          turn: player(),
          status: status(),
          moves: [{player(), coord()}]
        }
  @type error :: :game_over | :not_your_turn | :out_of_bounds | :occupied | :not_adjacent

  @in_a_row 5
  @sides [{0, -1}, {0, 1}, {-1, 0}, {1, 0}]
  # Each line direction once; the opposite direction is checked by negating it.
  @lines [{1, 0}, {0, 1}, {1, 1}, {1, -1}]

  @doc """
  A new game with `first`'s cell in the middle; the other player is next.
  Player 1 starts by default; a rematch lets the other player start (#024).
  """
  @spec new(pos_integer(), pos_integer(), player()) :: t()
  def new(width, height, first \\ 1) when width > 0 and height > 0 and first in [1, 2] do
    middle = {div(width, 2), div(height, 2)}
    game = %__MODULE__{width: width, height: height, turn: first}
    {:ok, game} = place(game, first, middle, _first_move? = true)
    game
  end

  @doc """
  Ends a running game with `loser` losing: they gave up, left or ran out of
  time (#024, #033). The winning line is empty.
  """
  @spec forfeit(t(), player()) :: {:ok, t()} | {:error, :game_over}
  def forfeit(%__MODULE__{status: :playing} = game, loser),
    do: {:ok, %{game | status: {:won, other(loser), []}}}

  def forfeit(_game, _loser), do: {:error, :game_over}

  @doc "The other player."
  @spec other(player()) :: player()
  def other(1), do: 2
  def other(2), do: 1

  @doc "Places a cell for `player`. Returns the updated game or why the move is not allowed."
  @spec place(t(), player(), coord()) :: {:ok, t()} | {:error, error()}
  def place(%__MODULE__{} = game, player, coord), do: place(game, player, coord, false)

  defp place(game, player, coord, first_move?) do
    with :ok <- check_playing(game),
         :ok <- check_turn(game, player),
         :ok <- check_legal(game, coord, first_move?) do
      {:ok, game |> put(player, coord) |> finish_move(player, coord)}
    end
  end

  @doc "Whether `coord` is a legal move right now (ignores whose turn it is)."
  @spec legal?(t(), coord()) :: boolean()
  def legal?(game, coord), do: game.status == :playing and check_legal(game, coord, false) == :ok

  @doc "All legal moves: empty cells touching an occupied cell on a side."
  @spec legal_moves(t()) :: MapSet.t(coord())
  def legal_moves(%__MODULE__{} = game) do
    for coord <- Map.keys(game.cells),
        neighbour <- sides(coord),
        in_bounds?(game, neighbour),
        not Map.has_key?(game.cells, neighbour),
        into: MapSet.new(),
        do: neighbour
  end

  @doc "The board as one byte per cell, row by row (0 = empty, 1/2 = player), for the canvas."
  @spec to_binary(t()) :: binary()
  def to_binary(%__MODULE__{width: w, height: h, cells: cells}) do
    for y <- 0..(h - 1), x <- 0..(w - 1), into: <<>>, do: <<Map.get(cells, {x, y}, 0)>>
  end

  @doc "The player owning `coord`, or nil."
  @spec at(t(), coord()) :: player() | nil
  def at(game, coord), do: Map.get(game.cells, coord)

  defp check_playing(%{status: :playing}), do: :ok
  defp check_playing(_game), do: {:error, :game_over}

  defp check_turn(%{turn: player}, player), do: :ok
  defp check_turn(_game, _player), do: {:error, :not_your_turn}

  defp check_legal(game, coord, first_move?) do
    cond do
      not in_bounds?(game, coord) -> {:error, :out_of_bounds}
      Map.has_key?(game.cells, coord) -> {:error, :occupied}
      first_move? -> :ok
      not Enum.any?(sides(coord), &Map.has_key?(game.cells, &1)) -> {:error, :not_adjacent}
      true -> :ok
    end
  end

  defp put(game, player, coord) do
    %{game | cells: Map.put(game.cells, coord, player), moves: [{player, coord} | game.moves]}
  end

  defp finish_move(game, player, coord) do
    cond do
      line = winning_line(game, player, coord) -> %{game | status: {:won, player, line}}
      Enum.empty?(legal_moves(game)) -> %{game | status: :draw}
      true -> %{game | turn: other(player)}
    end
  end

  # The longest line through `coord` with at least five of `player`'s cells, if any.
  defp winning_line(game, player, coord) do
    @lines
    |> Enum.map(fn {dx, dy} ->
      backwards = run(game, player, coord, {-dx, -dy}) |> Enum.reverse()
      backwards ++ [coord] ++ run(game, player, coord, {dx, dy})
    end)
    |> Enum.filter(&(length(&1) >= @in_a_row))
    |> Enum.max_by(&length/1, fn -> nil end)
  end

  # Consecutive cells of `player` from `coord` (exclusive) in direction `{dx, dy}`.
  defp run(game, player, {x, y}, {dx, dy}) do
    next = {x + dx, y + dy}

    if Map.get(game.cells, next) == player,
      do: [next | run(game, player, next, {dx, dy})],
      else: []
  end

  defp sides({x, y}), do: for({dx, dy} <- @sides, do: {x + dx, y + dy})

  defp in_bounds?(game, {x, y}), do: x >= 0 and y >= 0 and x < game.width and y < game.height
end
