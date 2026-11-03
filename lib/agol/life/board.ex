defmodule Agol.Life.Board do
  @moduledoc """
  A wrap-around (torus) Game of Life board.

  `cells` is a binary of `width * height` bytes, row by row. `0` is dead,
  any other value is a live cell of that colour (screensaver uses `1`).
  """

  alias Agol.Life.{Native, Rule}

  @enforce_keys [:width, :height, :cells]
  defstruct [:width, :height, :cells]

  @type coord :: {integer(), integer()}
  @type t :: %__MODULE__{width: pos_integer(), height: pos_integer(), cells: binary()}

  @doc "An empty board."
  @spec new(pos_integer(), pos_integer()) :: t()
  def new(width, height) when width > 0 and height > 0 do
    %__MODULE__{width: width, height: height, cells: :binary.copy(<<0>>, width * height)}
  end

  @doc "A board with the given live cells. Coordinates wrap around the edges."
  @spec from_cells(pos_integer(), pos_integer(), [coord()], pos_integer()) :: t()
  def from_cells(width, height, coords, colour \\ 1) do
    live =
      MapSet.new(coords, fn {x, y} -> Integer.mod(y, height) * width + Integer.mod(x, width) end)

    cells =
      for i <- 0..(width * height - 1), into: <<>> do
        if MapSet.member?(live, i), do: <<colour>>, else: <<0>>
      end

    %__MODULE__{width: width, height: height, cells: cells}
  end

  @doc "A board with the pattern's cells centred on it."
  @spec centered(pos_integer(), pos_integer(), [coord()], pos_integer(), pos_integer()) :: t()
  def centered(width, height, coords, pattern_width, pattern_height) do
    dx = div(width - pattern_width, 2)
    dy = div(height - pattern_height, 2)
    from_cells(width, height, Enum.map(coords, fn {x, y} -> {x + dx, y + dy} end))
  end

  @doc "A board where each cell is alive with probability `density`."
  @spec random(pos_integer(), pos_integer(), float()) :: t()
  def random(width, height, density) when density >= 0 and density <= 1 do
    cells =
      for _ <- 1..(width * height), into: <<>> do
        if :rand.uniform() < density, do: <<1>>, else: <<0>>
      end

    %__MODULE__{width: width, height: height, cells: cells}
  end

  @doc "The next generation."
  @spec step(t(), Rule.t()) :: t()
  def step(%__MODULE__{} = board, %Rule{} = rule) do
    %{
      board
      | cells: Native.step(board.cells, board.width, board.height, rule.birth, rule.survive)
    }
  end

  @spec live_count(t()) :: non_neg_integer()
  def live_count(%__MODULE__{cells: cells}), do: Native.live_count(cells)

  @doc "A hash of the cells, used to detect repeating boards."
  @spec hash(t()) :: non_neg_integer()
  def hash(%__MODULE__{cells: cells}), do: :erlang.phash2(cells, 4_294_967_296)

  @doc "The colour at `{x, y}` (0 = dead). Coordinates wrap around."
  @spec get(t(), integer(), integer()) :: non_neg_integer()
  def get(%__MODULE__{width: w, height: h, cells: cells}, x, y) do
    :binary.at(cells, Integer.mod(y, h) * w + Integer.mod(x, w))
  end

  @doc "Coordinates of all live cells, row by row."
  @spec live_cells(t()) :: [coord()]
  def live_cells(%__MODULE__{width: w, cells: cells}) do
    for {c, i} <- Enum.with_index(:binary.bin_to_list(cells)), c != 0, do: {rem(i, w), div(i, w)}
  end
end
