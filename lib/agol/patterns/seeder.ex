defmodule Agol.Patterns.Seeder do
  @moduledoc """
  Imports the RLE files in `priv/patterns` into the pattern library, plus the
  "Random" entry. Safe to run repeatedly: patterns are upserted by name.
  """

  alias Agol.Life.RLE

  @random_name "Random"

  def random_name, do: @random_name

  @spec run(Path.t()) :: [Agol.Patterns.Pattern.t()]
  def run(dir \\ Application.app_dir(:agol, "priv/patterns")) do
    random =
      Agol.Patterns.upsert_pattern!(%{
        name: @random_name,
        kind: :random,
        description: "A random board."
      })

    files =
      for path <- dir |> Path.join("*.rle") |> Path.wildcard() |> Enum.sort() do
        text = File.read!(path)
        rle = RLE.parse!(text)

        Agol.Patterns.upsert_pattern!(%{
          name: rle.name || Path.basename(path, ".rle"),
          kind: :rle,
          rle: text,
          description: Enum.join(rle.comments, " ")
        })
      end

    [random | files]
  end
end
