defmodule Agol.FiveInARow.RulesTest do
  use ExUnit.Case, async: true

  alias Agol.FiveInARow.Rules

  # Plays moves in order; each move is {player, {x, y}}.
  defp play(game, moves) do
    Enum.reduce(moves, game, fn {player, coord}, game ->
      {:ok, game} = Rules.place(game, player, coord)
      game
    end)
  end

  # A game in a given position (skips the move history), `turn` to move next.
  defp position(width, height, cells, turn) do
    %Rules{width: width, height: height, cells: Map.new(cells), turn: turn}
  end

  defp row(player, xs, y), do: for(x <- xs, do: {{x, y}, player})

  describe "start (rule 2)" do
    test "player 1's first cell is in the middle and player 2 moves next" do
      game = Rules.new(15, 11)
      assert game.cells == %{{7, 5} => 1}
      assert game.turn == 2
      assert game.status == :playing
      assert game.moves == [{1, {7, 5}}]
    end

    test "the middle of an even-sized board rounds down" do
      assert Rules.new(96, 47).cells == %{{48, 23} => 1}
    end
  end

  describe "turns (rule 1)" do
    test "players alternate, one cell each" do
      game = Rules.new(15, 15) |> play([{2, {8, 7}}])
      assert game.turn == 1
      assert {:error, :not_your_turn} = Rules.place(game, 2, {9, 7})
    end

    test "player 1 can't move twice at the start" do
      assert {:error, :not_your_turn} = Rules.place(Rules.new(15, 15), 1, {8, 7})
    end
  end

  describe "placing (rule 3)" do
    setup do: %{game: Rules.new(15, 15)}

    test "a cell touching another on a side is allowed", %{game: game} do
      for coord <- [{7, 6}, {7, 8}, {6, 7}, {8, 7}] do
        assert {:ok, _} = Rules.place(game, 2, coord)
      end
    end

    test "touching only diagonally is not enough", %{game: game} do
      assert {:error, :not_adjacent} = Rules.place(game, 2, {8, 8})
      assert {:error, :not_adjacent} = Rules.place(game, 2, {6, 6})
    end

    test "far away cells are not allowed", %{game: game} do
      assert {:error, :not_adjacent} = Rules.place(game, 2, {0, 0})
    end

    test "occupied cells are not allowed", %{game: game} do
      assert {:error, :occupied} = Rules.place(game, 2, {7, 7})
    end

    test "cells of both colours count as neighbours", %{game: game} do
      # Player 1 grows next to player 2's cell, not their own.
      game = play(game, [{2, {8, 7}}])
      assert {:ok, _} = Rules.place(game, 1, {8, 6})
    end

    test "legal_moves lists every empty cell touching an occupied cell on a side", %{game: game} do
      assert Rules.legal_moves(game) == MapSet.new([{7, 6}, {7, 8}, {6, 7}, {8, 7}])

      game = play(game, [{2, {8, 7}}])
      assert MapSet.size(Rules.legal_moves(game)) == 6
      assert Rules.legal?(game, {9, 7})
      refute Rules.legal?(game, {7, 7})
    end
  end

  describe "winning (rule 4)" do
    test "five in a row horizontally, played move by move" do
      game =
        Rules.new(15, 15)
        |> play([
          {2, {7, 8}},
          {1, {8, 7}},
          {2, {8, 8}},
          {1, {9, 7}},
          {2, {9, 8}},
          {1, {10, 7}},
          {2, {10, 8}}
        ])

      assert game.status == :playing
      {:ok, game} = Rules.place(game, 1, {11, 7})
      assert game.status == {:won, 1, [{7, 7}, {8, 7}, {9, 7}, {10, 7}, {11, 7}]}
    end

    test "five in a row vertically" do
      game = position(15, 15, for(y <- 3..6, do: {{4, y}, 2}) ++ [{{5, 7}, 1}], 2)
      {:ok, game} = Rules.place(game, 2, {4, 7})
      assert {:won, 2, [{4, 3}, {4, 4}, {4, 5}, {4, 6}, {4, 7}]} = game.status
    end

    test "five in a row diagonally, both directions" do
      down_right = for i <- 0..3, do: {{2 + i, 2 + i}, 1}
      game = position(15, 15, down_right ++ [{{6, 5}, 2}], 1)
      {:ok, game} = Rules.place(game, 1, {6, 6})
      assert {:won, 1, [{2, 2}, {3, 3}, {4, 4}, {5, 5}, {6, 6}]} = game.status

      up_right = for i <- 0..3, do: {{2 + i, 10 - i}, 1}
      game = position(15, 15, up_right ++ [{{6, 7}, 2}], 1)
      {:ok, game} = Rules.place(game, 1, {6, 6})
      assert {:won, 1, line} = game.status
      assert Enum.sort(line) == [{2, 10}, {3, 9}, {4, 8}, {5, 7}, {6, 6}]
    end

    test "filling a gap that makes six in a row also wins" do
      game = position(15, 15, row(1, [2, 3, 4, 6, 7], 5), 1)
      {:ok, game} = Rules.place(game, 1, {5, 5})
      assert {:won, 1, line} = game.status
      assert length(line) == 6
    end

    test "four in a row is not enough, and the other colour breaks a row" do
      game = position(15, 15, row(1, [2, 3, 4], 5) ++ row(2, [6], 5), 1)
      {:ok, game} = Rules.place(game, 1, {5, 5})
      assert game.status == :playing
      assert game.turn == 2
    end

    test "no more moves after a win" do
      game = position(15, 15, row(1, [2, 3, 4, 5], 5), 1)
      {:ok, game} = Rules.place(game, 1, {6, 5})
      assert {:error, :game_over} = Rules.place(game, 2, {7, 5})
      refute Rules.legal?(game, {7, 5})
    end
  end

  describe "edges (rule 5)" do
    test "cells outside the board are not allowed" do
      game = position(5, 5, [{{0, 0}, 1}], 2)
      assert {:error, :out_of_bounds} = Rules.place(game, 2, {-1, 0})
      assert {:error, :out_of_bounds} = Rules.place(game, 2, {0, 5})
      assert Rules.legal_moves(game) == MapSet.new([{1, 0}, {0, 1}])
    end

    test "rows do not continue across an edge" do
      game = position(10, 5, row(1, [8, 9, 0, 1], 2), 1)
      {:ok, game} = Rules.place(game, 1, {2, 2})
      assert game.status == :playing
    end
  end

  describe "draw (rule 6)" do
    test "the game is a draw when no legal move is left" do
      game = Rules.new(2, 1)
      assert game.cells == %{{1, 0} => 1}

      {:ok, game} = Rules.place(game, 2, {0, 0})
      assert game.status == :draw
      assert Rules.legal_moves(game) == MapSet.new()
    end
  end

  describe "who starts (#024 rematch)" do
    test "player 2 can start: their cell is in the middle and player 1 moves next" do
      game = Rules.new(9, 7, 2)
      assert game.cells == %{{4, 3} => 2}
      assert game.turn == 1
      assert game.moves == [{2, {4, 3}}]
    end
  end

  describe "forfeit (#024 give up / leave, #033 time out)" do
    test "the other player wins with an empty line" do
      game = Rules.new(9, 7)
      assert {:ok, %{status: {:won, 1, []}}} = Rules.forfeit(game, 2)
      assert {:ok, %{status: {:won, 2, []}}} = Rules.forfeit(game, 1)
    end

    test "a finished game can't be forfeited" do
      {:ok, game} = Rules.forfeit(Rules.new(9, 7), 2)
      assert {:error, :game_over} = Rules.forfeit(game, 1)
    end
  end
end
