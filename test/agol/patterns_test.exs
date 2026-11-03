defmodule Agol.PatternsTest do
  use Agol.DataCase, async: true

  alias Agol.Patterns
  alias Agol.Patterns.Seeder

  test "the seeder imports Random plus every RLE file" do
    seeded = Seeder.run()
    files = Path.wildcard("priv/patterns/*.rle")

    assert length(seeded) == length(files) + 1
    names = Patterns.list_patterns!() |> Enum.map(& &1.name) |> Enum.sort()
    assert "Random" in names
    assert "Glider" in names
    assert "Gosper glider gun" in names
  end

  test "the seeder can run twice without duplicates" do
    Seeder.run()
    Seeder.run()
    assert length(Patterns.list_patterns!()) == length(Path.wildcard("priv/patterns/*.rle")) + 1
  end

  test "patterns are looked up by name" do
    Seeder.run()
    assert %{kind: :rle, rle: rle} = Patterns.get_pattern_by_name!("Glider")
    assert rle =~ "bob$2bo$3o!"
    assert %{kind: :random, rle: nil} = Patterns.get_pattern_by_name!("Random")
  end

  test "an RLE pattern needs valid RLE text" do
    assert {:error, error} = Patterns.upsert_pattern(%{name: "Broken", kind: :rle})
    assert Exception.message(error) =~ "is required for RLE patterns"

    assert {:error, error} =
             Patterns.upsert_pattern(%{name: "Broken", kind: :rle, rle: "x = 1, y = 1\no"})

    assert Exception.message(error) =~ "missing '!'"
  end
end
