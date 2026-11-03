defmodule Agol.Life.BoardTest do
  use ExUnit.Case, async: true

  alias Agol.Life.{Board, Rule}

  @conway Rule.conway()

  test "new/2 creates an empty board" do
    board = Board.new(4, 3)
    assert byte_size(board.cells) == 12
    assert Board.live_count(board) == 0
  end

  test "from_cells/3 places cells and wraps coordinates" do
    board = Board.from_cells(4, 3, [{0, 0}, {5, 1}, {-1, -1}])
    assert Board.live_cells(board) == [{0, 0}, {1, 1}, {3, 2}]
  end

  test "centered/5 puts the pattern in the middle" do
    board = Board.centered(10, 10, [{0, 0}, {1, 1}], 2, 2)
    assert Board.live_cells(board) == [{4, 4}, {5, 5}]
  end

  test "random/3 respects the density roughly" do
    board = Board.random(190, 90, 0.25)
    share = Board.live_count(board) / (190 * 90)
    assert share > 0.22 and share < 0.28
  end

  test "random/3 with density 0 and 1" do
    assert Board.live_count(Board.random(10, 10, 0.0)) == 0
    assert Board.live_count(Board.random(10, 10, 1.0)) == 100
  end

  test "step/2 turns a blinker by 90 degrees (via the Rust NIF)" do
    horizontal = Board.from_cells(5, 5, [{1, 2}, {2, 2}, {3, 2}])
    vertical = Board.step(horizontal, @conway)
    assert Board.live_cells(vertical) == [{2, 1}, {2, 2}, {2, 3}]
    assert Board.step(vertical, @conway) == horizontal
  end

  test "step/2 wraps around the edges" do
    board = Board.from_cells(5, 5, [{4, 0}, {0, 0}, {1, 0}])
    assert Board.live_cells(Board.step(board, @conway)) == [{0, 0}, {0, 1}, {0, 4}]
  end

  test "hash/1 is equal for equal boards and differs otherwise" do
    a = Board.from_cells(5, 5, [{1, 1}])
    assert Board.hash(a) == Board.hash(Board.from_cells(5, 5, [{1, 1}]))
    refute Board.hash(a) == Board.hash(Board.from_cells(5, 5, [{2, 1}]))
  end

  test "get/3 reads a cell with wrap-around" do
    board = Board.from_cells(5, 5, [{0, 0}])
    assert Board.get(board, 0, 0) == 1
    assert Board.get(board, 5, 5) == 1
    assert Board.get(board, 1, 0) == 0
  end

  test "the NIF rejects a board of the wrong size" do
    assert_raise ArgumentError, fn -> Agol.Life.Native.step(<<0, 0, 0>>, 2, 2, 8, 12) end
  end
end
