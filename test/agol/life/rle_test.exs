defmodule Agol.Life.RLETest do
  use ExUnit.Case, async: true

  alias Agol.Life.{Board, RLE, Rule}

  test "parses a glider with name, comments and rule" do
    text = """
    #N Glider
    #C The smallest spaceship.
    x = 3, y = 3, rule = B3/S23
    bob$2bo$3o!
    """

    assert {:ok, rle} = RLE.parse(text)
    assert rle.name == "Glider"
    assert rle.comments == ["The smallest spaceship."]
    assert rle.rule == "B3/S23"
    assert {rle.width, rle.height} == {3, 3}
    assert rle.cells == [{1, 0}, {2, 1}, {0, 2}, {1, 2}, {2, 2}]
  end

  test "handles run counts, multi-line bodies and blank rows" do
    text = "x = 4, y = 3\n2o\n2b$\n2$4o!"
    assert {:ok, rle} = RLE.parse(text)
    assert rle.cells == [{0, 0}, {1, 0}, {0, 3}, {1, 3}, {2, 3}, {3, 3}]
  end

  test "works without a rule and comments" do
    assert {:ok, %RLE{rule: nil, name: nil, comments: []}} = RLE.parse("x = 1, y = 1\no!")
  end

  test "returns errors for broken input" do
    assert {:error, "missing header line"} = RLE.parse("#N only a comment")
    assert {:error, "invalid header: " <> _} = RLE.parse("x = a, y = 1\no!")
    assert {:error, "missing '!' at end of pattern"} = RLE.parse("x = 1, y = 1\no")
    assert {:error, "unexpected character \"?\""} = RLE.parse("x = 1, y = 1\no?!")
    assert_raise ArgumentError, fn -> RLE.parse!("") end
  end

  describe "pattern files in priv/patterns" do
    for path <- Path.wildcard("priv/patterns/*.rle") do
      @path path
      test "#{Path.basename(path)} parses and fits its header" do
        rle = RLE.parse!(File.read!(@path))
        assert rle.name
        assert rle.cells != []
        assert Enum.all?(rle.cells, fn {x, y} -> x < rle.width and y < rle.height end)
      end
    end

    test "Diehard dies out after exactly 130 generations" do
      rle = RLE.parse!(File.read!("priv/patterns/diehard.rle"))
      board = Board.centered(190, 90, rle.cells, rle.width, rle.height)
      after_129 = Enum.reduce(1..129, board, fn _, b -> Board.step(b, Rule.conway()) end)

      assert Board.live_count(after_129) > 0
      assert Board.live_count(Board.step(after_129, Rule.conway())) == 0
    end

    test "Pulsar has period 3" do
      rle = RLE.parse!(File.read!("priv/patterns/pulsar.rle"))
      board = Board.centered(190, 90, rle.cells, rle.width, rle.height)
      steps = Stream.iterate(board, &Board.step(&1, Rule.conway())) |> Enum.take(4)

      assert Enum.at(steps, 3) == board
      refute Enum.at(steps, 1) == board
    end
  end
end
