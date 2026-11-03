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

  test "broadcasts generation 0 with the pattern centred on the 190 x 90 board" do
    start(@diehard)

    assert_receive {:generation, %{generation: 0, live: 7, pattern: "Diehard", board: board}}
    assert {board.width, board.height} == {190, 90}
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
    assert live > 0.2 * 190 * 90 and live < 0.3 * 190 * 90
  end

  test "stops and reports the stall when the board dies out" do
    pid = start(@diehard)
    ref = Process.monitor(pid)

    Enum.each(1..129, fn _ -> assert :ok = Game.tick(pid) end)
    assert :stalled = Game.tick(pid)

    assert_receive {:stalled, %{generation: 130, reason: :empty, pattern: "Diehard"}}
    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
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
