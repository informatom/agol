defmodule AgolWeb.FiveLiveTest do
  use AgolWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Agol.FiveInARow.Server

  # Start every test without games left over from other tests.
  setup do
    for {_, pid, _, _} <- DynamicSupervisor.which_children(Agol.FiveInARow.Supervisor) do
      DynamicSupervisor.terminate_child(Agol.FiveInARow.Supervisor, pid)
    end

    :ok
  end

  @big %{"width" => 1920, "height" => 913}
  @small %{"width" => 1000, "height" => 610}

  # One browser tab: its own player id and window size.
  defp tab(player, viewport \\ @big) do
    put_connect_params(build_conn(), %{"player" => player, "viewport" => viewport})
  end

  defp create_game(name \\ "Alice", colour \\ "green") do
    {:ok, lobby, _} = live(tab("tab-alice"), ~p"/five")

    {:error, {:live_redirect, %{to: "/five/" <> id}}} =
      lobby |> form("#create-form", %{name: name, colour: colour}) |> render_submit()

    id
  end

  defp play(view, x, y), do: render_hook(view, "place", %{"x" => x, "y" => y})

  describe "lobby" do
    test "shows the rules, the create form and no open games" do
      {:ok, view, _} = live(tab("tab-alice"), ~p"/five")

      assert render(view) =~ "First with five in a row wins."
      assert has_element?(view, "#create-form")
      assert has_element?(view, "#open-games", "No open games yet")

      for colour <- Agol.FiveInARow.Colours.all(),
          do: assert(has_element?(view, "#colour-picker-#{colour}"))
    end

    test "creating needs a nickname" do
      {:ok, view, _} = live(tab("tab-alice"), ~p"/five")
      view |> form("#create-form", %{name: " ", colour: "green"}) |> render_submit()
      assert has_element?(view, "#create-error", "Please enter a nickname.")
    end

    test "open games appear for others and disappear once started" do
      {:ok, bob_lobby, _} = live(tab("tab-bob"), ~p"/five")
      id = create_game()

      assert has_element?(bob_lobby, "#open-#{id}", "Alice")

      {:ok, alice, _} = live(tab("tab-alice"), ~p"/five/#{id}")
      {:ok, bob, _} = live(tab("tab-bob"), ~p"/five/#{id}")
      bob |> form("#join-form", %{name: "Bob", colour: "red"}) |> render_submit()
      assert render(alice) =~ "Bob"

      refute has_element?(bob_lobby, "#open-#{id}")
    end
  end

  describe "a game" do
    test "the creator waits with a share link" do
      id = create_game()
      {:ok, view, _} = live(tab("tab-alice"), ~p"/five/#{id}")

      assert has_element?(view, "#waiting", "Waiting for an opponent")
      assert has_element?(view, ~s(#share-link[value$="/five/#{id}"]))
    end

    test "the joiner only gets colours that contrast with player 1" do
      id = create_game("Alice", "green")
      {:ok, view, _} = live(tab("tab-bob"), ~p"/five/#{id}")

      assert has_element?(view, "#join-form", "Alice is waiting")
      refute has_element?(view, "#colour-picker-green")
      refute has_element?(view, "#colour-picker-lime")
      refute has_element?(view, "#colour-picker-teal")
      assert has_element?(view, "#colour-picker-red")
    end

    test "two tabs play until one wins" do
      id = create_game()
      {:ok, alice, _} = live(tab("tab-alice", @big), ~p"/five/#{id}")
      {:ok, bob, _} = live(tab("tab-bob", @small), ~p"/five/#{id}")

      bob |> form("#join-form", %{name: "Bob", colour: "red"}) |> render_submit()

      # The board fits both windows: 50 x 30 cells; Alice's first cell is in the middle.
      assert_push_event(bob, "five", %{
        width: 50,
        height: 30,
        myTurn: "red",
        colours: ["", "green", "red"]
      })

      assert_push_event(alice, "five", %{width: 50, height: 30, myTurn: nil})
      assert has_element?(bob, "#turn", "your turn")
      assert has_element?(alice, "#turn", "Bob's turn")

      for {view, x, y} <- [
            {bob, 25, 16},
            {alice, 26, 15},
            {bob, 26, 16},
            {alice, 27, 15},
            {bob, 27, 16},
            {alice, 28, 15},
            {bob, 28, 16}
          ] do
        play(view, x, y)
      end

      assert has_element?(alice, "#turn", "your turn")
      play(alice, 29, 15)

      assert has_element?(alice, "#result h2", "You win!")
      assert has_element?(bob, "#result h2", "Alice wins")
      assert render(bob) =~ "5 in a row after 9 cells."
      assert_push_event(bob, "five", %{highlight: [775, 776, 777, 778, 779]})
    end

    test "moves out of turn or not next to a cell are ignored" do
      id = create_game()
      {:ok, alice, _} = live(tab("tab-alice"), ~p"/five/#{id}")
      {:ok, bob, _} = live(tab("tab-bob"), ~p"/five/#{id}")
      bob |> form("#join-form", %{name: "Bob", colour: "red"}) |> render_submit()
      {:ok, game} = Server.get(id)

      play(alice, 0, 0)
      play(bob, 0, 0)
      assert {:ok, ^game} = Server.get(id)
    end

    test "others can watch a full game but not play" do
      id = create_game()
      {:ok, _alice, _} = live(tab("tab-alice"), ~p"/five/#{id}")
      {:ok, bob, _} = live(tab("tab-bob"), ~p"/five/#{id}")
      bob |> form("#join-form", %{name: "Bob", colour: "red"}) |> render_submit()

      {:ok, carol, _} = live(tab("tab-carol"), ~p"/five/#{id}")
      assert has_element?(carol, "#five-board")
      assert has_element?(carol, "#turn", "Bob's turn")
      refute render(carol) =~ "(you)"

      {:ok, game} = Server.get(id)
      play(carol, 25, 16)
      assert {:ok, ^game} = Server.get(id)
    end

    test "a reload keeps your seat" do
      id = create_game()
      {:ok, _alice, _} = live(tab("tab-alice"), ~p"/five/#{id}")
      {:ok, bob, _} = live(tab("tab-bob"), ~p"/five/#{id}")
      bob |> form("#join-form", %{name: "Bob", colour: "red"}) |> render_submit()

      {:ok, bob_again, _} = live(tab("tab-bob"), ~p"/five/#{id}")
      assert has_element?(bob_again, "#turn", "your turn")
      assert render(bob_again) =~ "Bob (you)"
    end

    test "an unknown game shows a way back to the lobby" do
      {:ok, view, _} = live(tab("tab-alice"), ~p"/five/nope")
      assert has_element?(view, "#not-found", "Game not found")
    end
  end
end
