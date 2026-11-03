defmodule Agol.Life.Rule do
  @moduledoc """
  A Life-like rule in B/S notation, e.g. `"B3/S23"` (Conway) or `"B36/S23"` (HighLife).

  `birth` and `survive` are bit masks: bit `n` set means "with `n` live neighbours".
  """

  @enforce_keys [:notation, :birth, :survive]
  defstruct [:notation, :birth, :survive]

  @type t :: %__MODULE__{
          notation: String.t(),
          birth: non_neg_integer(),
          survive: non_neg_integer()
        }

  @doc "Conway's Game of Life, B3/S23."
  @spec conway() :: t()
  def conway, do: parse!("B3/S23")

  @spec parse(String.t()) :: {:ok, t()} | {:error, :invalid_rule}
  def parse(notation) when is_binary(notation) do
    case Regex.run(~r{^B([0-8]*)/S([0-8]*)$}i, String.trim(notation)) do
      [_, birth, survive] ->
        {:ok,
         %__MODULE__{
           notation: "B#{birth}/S#{survive}",
           birth: mask(birth),
           survive: mask(survive)
         }}

      nil ->
        {:error, :invalid_rule}
    end
  end

  @spec parse!(String.t()) :: t()
  def parse!(notation) do
    case parse(notation) do
      {:ok, rule} -> rule
      {:error, _} -> raise ArgumentError, "invalid rule: #{inspect(notation)}"
    end
  end

  defp mask(digits) do
    digits
    |> String.graphemes()
    |> Enum.reduce(0, fn d, acc -> Bitwise.bor(acc, Bitwise.bsl(1, String.to_integer(d))) end)
  end
end
