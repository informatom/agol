defmodule Agol.Life.Native do
  @moduledoc """
  Rust NIF that computes Game of Life generations (crate `native/agol_life`).

  Use `Agol.Life.Board` instead of calling this module directly.
  """
  use Rustler, otp_app: :agol, crate: "agol_life"

  @doc "Computes the next generation. `birth` and `survive` are rule bit masks."
  @spec step(binary(), pos_integer(), pos_integer(), non_neg_integer(), non_neg_integer()) ::
          binary()
  def step(_cells, _width, _height, _birth, _survive), do: :erlang.nif_error(:nif_not_loaded)

  @doc "Counts the live cells."
  @spec live_count(binary()) :: non_neg_integer()
  def live_count(_cells), do: :erlang.nif_error(:nif_not_loaded)
end
