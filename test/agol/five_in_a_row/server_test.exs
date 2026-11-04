defmodule Agol.FiveInARow.ServerTest do
  use ExUnit.Case, async: false

  alias Agol.FiveInARow.Server

  @alice %{id: "tab-alice", name: "Alice", colour: "green"}
  @bob %{id: "tab-bob", name: "Bob", colour: "red"}
  @big %{"width" => 1920, "height" => 913}
  @small %{"width" => 1000, "height" => 610}

  # The test process watches as Alice.
  defp create!(viewport \\ @big) do
    {:ok, id} = Server.create(@alice, viewport)
    Phoenix.PubSub.subscribe(Agol.PubSub, Server.topic(id))
    {:ok, _} = Server.watch(id, @alice.id)
    id
  end

  # A separate viewer process (a browser tab) for `player_id`; send it :stop to close it.
  defp viewer(id, player_id) do
    test = self()

    pid =
      spawn(fn ->
        {:ok, _} = Server.watch(id, player_id)
        send(test, :watching)
        receive(do: (:stop -> :ok))
      end)

    assert_receive :watching
    pid
  end

  defp close(pid) do
    ref = Process.monitor(pid)
    send(pid, :stop)
    assert_receive {:DOWN, ^ref, _, _, _}
  end

  # A game both players joined and got ready for; Bob has a tab open too.
  defp start!(viewports \\ {@big, @big}) do
    {alice_viewport, bob_viewport} = viewports
    id = create!(alice_viewport)
    viewer(id, @bob.id)
    {:ok, _} = Server.join(id, @bob, bob_viewport)
    {:ok, _} = Server.ready(id, @alice.id)
    {:ok, game} = Server.ready(id, @bob.id)
    {id, game}
  end

  defp put_timeouts(timeouts) do
    old = Application.fetch_env!(:agol, :five_in_a_row)
    Application.put_env(:agol, :five_in_a_row, Keyword.merge(old, timeouts))
    on_exit(fn -> Application.put_env(:agol, :five_in_a_row, old) end)
  end

  defp flush_five do
    receive do
      {:five, _} -> flush_five()
    after
      0 -> :ok
    end
  end

  test "create starts a waiting game with player 1" do
    id = create!()
    assert {:ok, game} = Server.get(id)
    assert game.status == :waiting
    assert game.players == %{1 => @alice}
    assert game.rules == nil
  end

  test "create validates name and colour" do
    assert {:error, :name_required} = Server.create(%{@alice | name: "  "}, @big)
    assert {:error, :colour_not_allowed} = Server.create(%{@alice | colour: "beige"}, @big)
    assert {:error, :no_player_id} = Server.create(%{@alice | id: ""}, @big)
  end

  test "names are trimmed and limited to 20 characters" do
    {:ok, id} = Server.create(%{@alice | name: "  " <> String.duplicate("x", 30)}, @big)
    {:ok, game} = Server.get(id)
    assert game.players[1].name == String.duplicate("x", 20)
  end

  describe "getting ready (#022)" do
    test "joining shows the board size both windows fit" do
      id = create!(@big)
      assert {:ok, game} = Server.join(id, @bob, @small)

      assert game.status == :ready
      assert game.players[2] == @bob
      # 1920 x 913 fits 96 x 45 cells, 1000 x 610 fits 50 x 30: both see 50 x 30.
      assert game.size == {50, 30}
      assert game.ready == []
      assert game.rules == nil
      assert_receive {:five, %{status: :ready}}
    end

    test "the size follows resized windows until both are ready" do
      id = create!(@big)
      {:ok, _} = Server.join(id, @bob, @small)

      assert {:ok, %{size: {60, 40}}} =
               Server.viewport(id, @bob.id, %{"width" => 1200, "height" => 800})

      # Pressing Ready doesn't fix the size yet.
      {:ok, _} = Server.ready(id, @alice.id)

      assert {:ok, %{size: {96, 40}, ready: [1]}} =
               Server.viewport(id, @bob.id, %{"width" => 2400, "height" => 800})

      assert {:error, :not_a_player} = Server.viewport(id, "tab-carol", @small)
    end

    test "the game starts once both are ready, on the size at that moment" do
      id = create!(@big)
      {:ok, _} = Server.join(id, @bob, @small)
      assert {:error, :not_a_player} = Server.ready(id, "tab-carol")
      assert {:ok, %{status: :ready}} = Server.ready(id, @bob.id)
      assert {:ok, game} = Server.ready(id, @alice.id)

      assert game.status == :playing
      assert {game.rules.width, game.rules.height} == {50, 30}
      assert game.rules.cells == %{{25, 15} => 1}
      assert is_integer(game.turn_deadline)

      assert {:error, :size_fixed} = Server.viewport(id, @bob.id, @big)
      assert {:error, :not_ready} = Server.ready(id, @bob.id)
    end
  end

  test "player 2 must pick a contrasting colour" do
    id = create!()
    assert {:error, :colour_not_allowed} = Server.join(id, %{@bob | colour: "lime"}, @big)
    assert {:error, :colour_not_allowed} = Server.join(id, %{@bob | colour: "green"}, @big)
  end

  test "nobody can join twice or join a full game" do
    id = create!()
    assert {:error, :already_joined} = Server.join(id, %{@alice | colour: "red"}, @big)
    {:ok, _} = Server.join(id, @bob, @big)
    assert {:error, :full} = Server.join(id, %{@bob | id: "tab-carol"}, @big)
  end

  test "players place cells in turn until someone wins" do
    {id, game} = start!({@big, @small})
    {mx, my} = {div(game.rules.width, 2), div(game.rules.height, 2)}

    assert {:error, :not_your_turn} = Server.place(id, @alice.id, {mx + 1, my})
    assert {:error, :not_a_player} = Server.place(id, "tab-carol", {mx + 1, my})
    assert {:error, :not_adjacent} = Server.place(id, @bob.id, {0, 0})

    moves = [
      {@bob, {mx, my + 1}},
      {@alice, {mx + 1, my}},
      {@bob, {mx + 1, my + 1}},
      {@alice, {mx + 2, my}},
      {@bob, {mx + 2, my + 1}},
      {@alice, {mx + 3, my}},
      {@bob, {mx + 3, my + 1}}
    ]

    for {player, coord} <- moves, do: {:ok, _} = Server.place(id, player.id, coord)

    assert {:ok, game} = Server.place(id, @alice.id, {mx + 4, my})
    assert game.status == :finished
    assert game.end_reason == :five
    assert game.turn_deadline == nil
    assert {:won, 1, _line} = game.rules.status
    assert_receive {:five, %{status: :finished}}
    assert {:error, :not_playing} = Server.place(id, @bob.id, {mx + 4, my + 1})
  end

  describe "giving up and rematch (#024)" do
    test "giving up lets the other player win" do
      {id, _game} = start!()
      assert {:error, :not_a_player} = Server.give_up(id, "tab-carol")
      assert {:ok, game} = Server.give_up(id, @bob.id)

      assert game.status == :finished
      assert game.end_reason == :gave_up
      assert {:won, 1, []} = game.rules.status
      assert {:error, :not_playing} = Server.give_up(id, @alice.id)
    end

    test "a rematch needs both players; the other player starts on the same board" do
      {id, first} = start!({@big, @small})
      assert {:error, :not_finished} = Server.rematch(id, @alice.id)
      {:ok, _} = Server.give_up(id, @alice.id)

      assert {:ok, %{status: :finished, rematch: [2]}} = Server.rematch(id, @bob.id)
      assert {:error, :not_a_player} = Server.rematch(id, "tab-carol")
      assert {:ok, game} = Server.rematch(id, @alice.id)

      assert game.status == :playing
      assert game.rematch == []
      assert game.end_reason == nil
      assert {game.rules.width, game.rules.height} == {first.rules.width, first.rules.height}
      # Player 2's cell is in the middle; player 1 moves next.
      assert game.rules.cells == %{{25, 15} => 2}
      assert game.rules.turn == 1

      # And the next rematch swaps back.
      {:ok, _} = Server.give_up(id, @bob.id)
      {:ok, _} = Server.rematch(id, @alice.id)
      {:ok, game} = Server.rematch(id, @bob.id)
      assert game.rules.cells == %{{25, 15} => 1}
    end
  end

  describe "time limit per turn (#033)" do
    test "running out of time loses the game" do
      put_timeouts(turn_timeout: 50)
      {_id, game} = start!()
      # Bob moves first and does nothing.
      assert game.rules.turn == 2
      assert_receive {:five, %{status: :finished, end_reason: :timeout} = game}, 500
      assert {:won, 1, []} = game.rules.status
    end

    test "every move restarts the clock" do
      put_timeouts(turn_timeout: 150)
      {id, game} = start!()
      {mx, my} = {div(game.rules.width, 2), div(game.rules.height, 2)}

      Process.sleep(100)
      {:ok, _} = Server.place(id, @bob.id, {mx, my + 1})
      Process.sleep(100)
      {:ok, game} = Server.get(id)
      assert game.status == :playing

      assert_receive {:five, %{status: :finished, end_reason: :timeout} = game}, 500
      assert {:won, 2, []} = game.rules.status
    end
  end

  describe "leaving (#024)" do
    test "a player who leaves while playing loses after the leave timeout" do
      put_timeouts(leave_timeout: 50)
      id = create!()
      bob_tab = viewer(id, @bob.id)
      {:ok, _} = Server.join(id, @bob, @big)
      {:ok, _} = Server.ready(id, @alice.id)
      {:ok, %{away: away}} = Server.ready(id, @bob.id)
      assert away == %{}

      close(bob_tab)
      assert_receive {:five, %{away: %{2 => deadline}}}
      assert is_integer(deadline)

      assert_receive {:five, %{status: :finished, end_reason: :left} = game}, 500
      assert {:won, 1, []} = game.rules.status
      assert game.away == %{}
    end

    test "coming back in time keeps the game going" do
      put_timeouts(leave_timeout: 100)
      id = create!()
      bob_tab = viewer(id, @bob.id)
      {:ok, _} = Server.join(id, @bob, @big)
      {:ok, _} = Server.ready(id, @alice.id)
      {:ok, _} = Server.ready(id, @bob.id)

      close(bob_tab)
      assert_receive {:five, %{away: %{2 => _}}}
      _bob_again = viewer(id, @bob.id)
      assert_receive {:five, %{away: away}} when away == %{}

      Process.sleep(150)
      assert {:ok, %{status: :playing}} = Server.get(id)
    end

    test "nobody counts as away before the game starts" do
      id = create!()
      {:ok, game} = Server.join(id, @bob, @big)
      assert game.away == %{}
    end
  end

  test "watchers are distinct viewers that aren't players (#029)" do
    {id, _game} = start!()
    assert {:ok, %{watchers: 0}} = Server.get(id)

    carol = viewer(id, "tab-carol")
    _carol_reconnecting = viewer(id, "tab-carol")
    _dave = viewer(id, "tab-dave")
    assert {:ok, %{watchers: 2}} = Server.get(id)

    flush_five()
    close(carol)
    assert {:ok, %{watchers: 2}} = Server.get(id)
  end

  test "list_open shows only games waiting for player 2" do
    waiting = create!()
    joined = create!()
    {:ok, _} = Server.join(joined, @bob, @big)

    ids = Enum.map(Server.list_open(), & &1.id)
    assert waiting in ids
    refute joined in ids
  end

  test "list_running shows games getting ready or playing, not open or finished ones" do
    open = create!()
    ready = create!()
    {:ok, _} = Server.join(ready, @bob, @big)
    {playing, _} = start!()
    {finished, _} = start!()
    {:ok, _} = Server.give_up(finished, @bob.id)

    ids = Enum.map(Server.list_running(), & &1.id)
    assert ready in ids
    assert playing in ids
    refute open in ids
    refute finished in ids
  end

  test "the lobby is told when a game starts or a rematch begins" do
    {id, _} = start!()
    {:ok, _} = Server.give_up(id, @bob.id)
    Phoenix.PubSub.subscribe(Agol.PubSub, Server.lobby_topic())
    {:ok, _} = Server.rematch(id, @alice.id)
    {:ok, _} = Server.rematch(id, @bob.id)
    assert_receive :lobby_changed
  end

  test "the lobby is told about new and started games" do
    Phoenix.PubSub.subscribe(Agol.PubSub, Server.lobby_topic())
    id = create!()
    assert_receive :lobby_changed
    {:ok, _} = Server.join(id, @bob, @big)
    assert_receive :lobby_changed
  end

  test "a game nobody watches ends after the idle timeout" do
    {:ok, id} = Server.create(@alice, @big)
    [{pid, _}] = Registry.lookup(Agol.FiveInARow.Registry, id)
    ref = Process.monitor(pid)

    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}, 500
    assert {:error, :not_found} = Server.get(id)
  end

  test "a game ends once its last viewer is gone, not before" do
    {:ok, id} = Server.create(@alice, @big)
    [{pid, _}] = Registry.lookup(Agol.FiveInARow.Registry, id)
    ref = Process.monitor(pid)

    viewer =
      spawn(fn ->
        {:ok, _} = Server.watch(id, "tab-carol")
        receive(do: (:stop -> :ok))
      end)

    Process.sleep(150)
    assert Process.alive?(pid)

    send(viewer, :stop)
    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}, 500
  end

  test "unknown games are not found" do
    assert {:error, :not_found} = Server.get("nope")
    assert {:error, :not_found} = Server.join("nope", @bob, @big)
  end
end
