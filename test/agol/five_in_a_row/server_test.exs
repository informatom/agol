defmodule Agol.FiveInARow.ServerTest do
  use ExUnit.Case, async: false

  alias Agol.FiveInARow.Server

  @alice %{id: "tab-alice", name: "Alice", colour: "green"}
  @bob %{id: "tab-bob", name: "Bob", colour: "red"}
  @big %{"width" => 1920, "height" => 913}
  @small %{"width" => 1000, "height" => 610}

  defp create!(viewport \\ @big) do
    {:ok, id} = Server.create(@alice, viewport)
    Phoenix.PubSub.subscribe(Agol.PubSub, Server.topic(id))
    {:ok, _} = Server.watch(id)
    id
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

  test "joining starts the game on the board both windows fit" do
    id = create!(@big)
    assert {:ok, game} = Server.join(id, @bob, @small)

    assert game.status == :playing
    assert game.players[2] == @bob
    # 1920 x 913 fits 96 x 45 cells, 1000 x 610 fits 50 x 30: both see 50 x 30.
    assert {game.rules.width, game.rules.height} == {50, 30}
    assert game.rules.cells == %{{25, 15} => 1}
    assert_receive {:five, %{status: :playing}}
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
    id = create!()
    {:ok, game} = Server.join(id, @bob, @small)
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
    assert {:won, 1, _line} = game.rules.status
    assert_receive {:five, %{status: :finished}}
    assert {:error, :not_playing} = Server.place(id, @bob.id, {mx + 4, my + 1})
  end

  test "list_open shows only games waiting for player 2" do
    waiting = create!()
    playing = create!()
    {:ok, _} = Server.join(playing, @bob, @big)

    ids = Enum.map(Server.list_open(), & &1.id)
    assert waiting in ids
    refute playing in ids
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
        {:ok, _} = Server.watch(id)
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
