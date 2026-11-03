defmodule Agol.FiveInARow.Colours do
  @moduledoc """
  The 10 player colours (backlog #020).

  A colour is an identity like `"red"`. Each theme has its own variant
  (CSS variables `--colour-<id>` in `assets/css/app.css`): dark, ink-like for
  paper, neon for matrix. The colours sit on a wheel in this order; player 2
  can't pick player 1's colour or its two neighbours on the wheel.
  """

  @wheel ~w(red orange yellow lime green teal cyan blue violet magenta)

  @spec all() :: [String.t()]
  def all, do: @wheel

  @spec valid?(String.t()) :: boolean()
  def valid?(colour), do: colour in @wheel

  @doc """
  The colours player 2 may pick when player 1 has `taken`.

      iex> Agol.FiveInARow.Colours.allowed_against("green")
      ["red", "orange", "yellow", "cyan", "blue", "violet", "magenta"]
  """
  @spec allowed_against(String.t()) :: [String.t()]
  def allowed_against(taken) do
    case Enum.find_index(@wheel, &(&1 == taken)) do
      nil ->
        @wheel

      i ->
        n = length(@wheel)
        blocked = for d <- [-1, 0, 1], do: Enum.at(@wheel, Integer.mod(i + d, n))
        @wheel -- blocked
    end
  end
end
