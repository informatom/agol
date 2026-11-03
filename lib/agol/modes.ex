defmodule Agol.Modes do
  @moduledoc """
  The game modes (backlog #003), in the order they are offered.
  Modes with `available: false` are shown but can't be chosen yet.
  """

  @modes [
    %{
      id: "screensaver",
      name: "Screensaver",
      description: "Watch a pattern evolve on its own.",
      available: true
    },
    %{
      id: "two_colour",
      name: "Two-colour placement",
      description: "Two players place cells in turns; most cells wins.",
      available: false
    }
  ]

  @type mode :: %{id: String.t(), name: String.t(), description: String.t(), available: boolean()}

  @spec list() :: [mode()]
  def list, do: @modes

  @doc "An available mode by id, or nil."
  @spec available(String.t()) :: mode() | nil
  def available(id), do: Enum.find(@modes, &(&1.id == id and &1.available))
end
