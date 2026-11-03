defmodule Agol.Life.StallDetectorTest do
  use ExUnit.Case, async: true

  alias Agol.Life.{Board, Rule, StallDetector}

  defp run(board, detector, generations) do
    Enum.reduce_while(1..generations, {board, detector}, fn generation, {board, detector} ->
      board = Board.step(board, Rule.conway())

      case StallDetector.check(detector, board) do
        {:ok, detector} -> {:cont, {board, detector}}
        {:stalled, reason, _} -> {:halt, {:stalled, reason, generation}}
      end
    end)
  end

  test "an empty board is stalled" do
    assert {:stalled, :empty, _} = StallDetector.check(StallDetector.new(), Board.new(5, 5))
  end

  test "a still life stalls with period 1" do
    block = Board.from_cells(6, 6, [{2, 2}, {3, 2}, {2, 3}, {3, 3}])
    {:ok, detector} = StallDetector.check(StallDetector.new(), block)
    assert {:stalled, {:repeat, 1}, 1} = run(block, detector, 5)
  end

  test "a blinker stalls with period 2" do
    blinker = Board.from_cells(5, 5, [{1, 2}, {2, 2}, {3, 2}])
    detector = StallDetector.new(flat_window: 100)
    {:ok, detector} = StallDetector.check(detector, blinker)
    assert {:stalled, {:repeat, 2}, 2} = run(blinker, detector, 5)
  end

  test "repeats longer than the history are not caught by the hash check" do
    blinker = Board.from_cells(5, 5, [{1, 2}, {2, 2}, {3, 2}])
    detector = StallDetector.new(history_size: 1, flat_window: 100)
    {:ok, detector} = StallDetector.check(detector, blinker)
    assert {_board, %StallDetector{}} = run(blinker, detector, 10)
  end

  test "a lone glider stalls via the flat population rule" do
    glider = Board.from_cells(190, 90, [{1, 0}, {2, 1}, {0, 2}, {1, 2}, {2, 2}])
    {:ok, detector} = StallDetector.check(StallDetector.new(flat_window: 10), glider)
    # 10 boards in the window: the start board plus 9 generations.
    assert {:stalled, :flat_population, 9} = run(glider, detector, 20)
  end

  test "with the default 200-generation window a glider flies for 199 generations" do
    glider = Board.from_cells(96, 47, [{1, 0}, {2, 1}, {0, 2}, {1, 2}, {2, 2}])
    {:ok, detector} = StallDetector.check(StallDetector.new(), glider)
    assert {:stalled, :flat_population, 199} = run(glider, detector, 300)
  end

  test "flat population respects the tolerance" do
    detector = StallDetector.new(flat_window: 3, flat_tolerance: 0.1, history_size: 0)

    boards =
      for n <- [100, 95, 91],
          do: Board.from_cells(20, 20, for(i <- 1..n, do: {rem(i, 20), div(i, 20)}))

    result =
      Enum.reduce(boards, {:ok, detector}, fn board, {:ok, d} -> StallDetector.check(d, board) end)

    assert {:stalled, :flat_population, _} = result

    boards =
      for n <- [100, 95, 89],
          do: Board.from_cells(20, 20, for(i <- 1..n, do: {rem(i, 20), div(i, 20)}))

    assert {:ok, _} =
             Enum.reduce(boards, {:ok, detector}, fn board, {:ok, d} ->
               StallDetector.check(d, board)
             end)
  end
end
