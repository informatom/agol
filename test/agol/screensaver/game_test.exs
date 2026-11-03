defmodule Agol.Screensaver.GameTest do
  use ExUnit.Case, async: true

  alias Agol.Life.Board
  alias Agol.Screensaver.Game

  @diehard %{name: "Diehard", kind: :rle, rle: File.read!("priv/patterns/diehard.rle")}

  defp start(pattern, opts \\ []) do
    id = System.unique_integer([:positive])
    Phoenix.PubSub.subscribe(Agol.PubSub, Game.topic(id))
    {:ok, pid} = Game.start(Keyword.merge([id: id, pattern: pattern, interval: :manual], opts))
    pid
  end

  test "broadcasts generation 0 on the configured fallback board size" do
    start(@diehard)

    assert_receive {:generation, %{generation: 0, live: 7, pattern: "Diehard", board: board}}
    assert {board.width, board.height} == {95, 45}
  end

  test "uses the given board size and centres the pattern" do
    start(@diehard, width: 50, height: 30)

    assert_receive {:generation, %{generation: 0, board: board}}
    assert {board.width, board.height} == {50, 30}
    # Diehard is 8 x 3, so its top-left corner lands at x = 21, y = 13:
    # row 0 has a cell at x + 6, row 1 starts with a cell at x + 0.
    cells = Agol.Life.Board.live_cells(board)
    assert {27, 13} in cells
    assert {21, 14} in cells
  end

  test "advances one generation per tick" do
    pid = start(@diehard)
    assert_receive {:generation, %{generation: 0}}

    assert :ok = Game.tick(pid)
    assert_receive {:generation, %{generation: 1}}
  end

  test "a random pattern uses the configured density" do
    start(%{name: "Random", kind: :random})
    assert_receive {:generation, %{generation: 0, live: live}}
    assert live > 0.2 * 95 * 45 and live < 0.3 * 95 * 45
  end

  @block %{name: "Block", kind: :rle, rle: "x = 2, y = 2\n2o$2o!"}

  test "pauses and reports the stall when the board dies out" do
    pid = start(@diehard)

    Enum.each(1..129, fn _ -> assert :ok = Game.tick(pid) end)
    assert :stalled = Game.tick(pid)
    assert_receive {:stalled, %{generation: 130, reason: :empty, pattern: "Diehard"}}

    # Paused, not gone: further ticks do nothing.
    assert Process.alive?(pid)
    assert :stalled = Game.tick(pid)
    refute_receive {:generation, %{generation: 131}}
  end

  test "continue/1 resumes a stalled game with stall detection off" do
    pid = start(@block)
    assert :stalled = Game.tick(pid)
    assert_receive {:stalled, %{generation: 1, reason: {:repeat, 1}}}

    assert :ok = Game.continue(pid)
    Enum.each(2..20, fn _ -> assert :ok = Game.tick(pid) end)
    assert_receive {:generation, %{generation: 20, live: 4}}
    refute_receive {:stalled, _}
  end

  test "continue/1 is refused while the game is running" do
    pid = start(@block)
    assert {:error, :not_stalled} = Game.continue(pid)
  end

  test "continue/1 restarts the timer" do
    pid = start(@block, interval: 5)
    assert_receive {:stalled, %{generation: 1}}, 500

    assert :ok = Game.continue(pid)
    assert_receive {:generation, %{generation: 5}}, 500
  end

  test "stop/1 stops the game and ignores games that are already gone" do
    pid = start(@diehard)
    ref = Process.monitor(pid)

    assert :ok = Game.stop(pid)
    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
    assert :ok = Game.stop(pid)
  end

  test "an empty starting board stalls right away" do
    start(%{name: "Nothing", kind: :rle, rle: "x = 1, y = 1\nb!"})
    assert_receive {:stalled, %{generation: 0, reason: :empty}}
  end

  test "stops when the viewer exits" do
    viewer = spawn(fn -> receive(do: (:stop -> :ok)) end)
    pid = start(@diehard, viewer: viewer)
    ref = Process.monitor(pid)

    send(viewer, :stop)
    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
  end

  test "runs on its own with a timer interval" do
    start(@diehard, interval: 5)
    assert_receive {:generation, %{generation: 3, board: %Board{}}}, 500
  end
end
