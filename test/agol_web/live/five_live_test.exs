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
  defp tab(player, viewport \\ @big, extra \\ %{}) do
    params = Map.merge(%{"player" => player, "viewport" => viewport}, extra)
    put_connect_params(build_conn(), params)
  end

  defp create_game(name \\ "Alice", colour \\ "green") do
    {:ok, lobby, _} = live(tab("tab-alice"), ~p"/five")

    {:error, {:live_redirect, %{to: "/five/" <> id}}} =
      lobby |> form("#create-form", %{name: name, colour: colour}) |> render_submit()

    id
  end

  defp play(view, x, y), do: render_hook(view, "place", %{"x" => x, "y" => y})

  # Alice created the game, Bob joins; both press Ready.
  defp start_game(alice_viewport \\ @big, bob_viewport \\ @big) do
    id = create_game()
    {:ok, alice, _} = live(tab("tab-alice", alice_viewport), ~p"/five/#{id}")
    {:ok, bob, _} = live(tab("tab-bob", bob_viewport), ~p"/five/#{id}")
    bob |> form("#join-form", %{name: "Bob", colour: "red"}) |> render_submit()
    alice |> element("#ready-button") |> render_click()
    bob |> element("#ready-button") |> render_click()
    {id, alice, bob}
  end

  describe "lobby" do
    test "shows the rules, the create form and no open games" do
      {:ok, view, _} = live(tab("tab-alice"), ~p"/five")

      assert render(view) =~ "First with five in a row wins."
      assert has_element?(view, "#create-form")
      assert has_element?(view, "#open-games", "No open games yet")

      for colour <- Agol.FiveInARow.Colours.all(),
          do: assert(has_element?(view, "#colour-picker-#{colour}"))
    end

    test "the nickname remembered in this browser is filled in (#024)" do
      {:ok, view, _} = live(tab("tab-alice", @big, %{"nickname" => "  Alice "}), ~p"/five")
      assert has_element?(view, ~s(#create-form input[name="name"][value="Alice"]))

      {:ok, view, _} = live(tab("tab-alice"), ~p"/five")
      assert has_element?(view, ~s(#create-form input[name="name"][value=""]))
    end

    test "submitting tells the browser to remember the nickname" do
      {:ok, view, _} = live(tab("tab-alice"), ~p"/five")
      assert has_element?(view, ~s(#create-form[phx-submit*="agol:remember-name"]))
    end

    test "running games are listed for spectators until they finish (#029)" do
      {:ok, lobby, _} = live(tab("tab-carol"), ~p"/five")
      refute has_element?(lobby, "#running-games")

      {id, _alice, bob} = start_game()
      assert has_element?(lobby, "#running-#{id}", "Alice vs")
      assert has_element?(lobby, "#running-#{id}", "Bob")
      assert has_element?(lobby, ~s(#running-#{id} a[href="/five/#{id}"]), "Watch")

      bob |> element("#give-up") |> render_click()
      bob |> element("#confirm-give-up") |> render_click()
      refute has_element?(lobby, "#running-#{id}")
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
      {_id, alice, bob} = start_game(@big, @small)

      # The board fits both windows: 50 x 30 cells; Alice's first cell is in the middle.
      assert_push_event(bob, "five", %{
        width: 50,
        height: 30,
        myTurn: "red",
        colours: ["", "green", "red"]
      })

      # Alice's start cell (25, 15) is the last move: index 15 * 50 + 25.
      assert_push_event(alice, "five", %{width: 50, height: 30, myTurn: nil, last: 775})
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
      {id, alice, bob} = start_game()
      {:ok, game} = Server.get(id)

      play(alice, 0, 0)
      play(bob, 0, 0)
      assert {:ok, ^game} = Server.get(id)
    end

    test "others can watch a full game but not play" do
      {id, _alice, _bob} = start_game()

      {:ok, carol, _} = live(tab("tab-carol"), ~p"/five/#{id}")
      assert has_element?(carol, "#five-board")
      assert has_element?(carol, "#turn", "Bob's turn")
      refute render(carol) =~ "(you)"
      refute has_element?(carol, "#give-up")

      {:ok, game} = Server.get(id)
      play(carol, 25, 16)
      assert {:ok, ^game} = Server.get(id)
    end

    test "a reload keeps your seat" do
      {id, _alice, _bob} = start_game()

      {:ok, bob_again, _} = live(tab("tab-bob"), ~p"/five/#{id}")
      assert has_element?(bob_again, "#turn", "your turn")
      assert render(bob_again) =~ "Bob (you)"
    end

    test "after joining, both get ready on a board size that follows their windows (#022)" do
      id = create_game()
      {:ok, alice, _} = live(tab("tab-alice", @big), ~p"/five/#{id}")
      {:ok, bob, _} = live(tab("tab-bob", @small), ~p"/five/#{id}")
      bob |> form("#join-form", %{name: "Bob", colour: "red"}) |> render_submit()

      assert has_element?(alice, "#ready h1", "Get ready")
      assert has_element?(alice, "#board-size", "50 × 30")

      render_hook(bob, "viewport", %{"width" => 1200, "height" => 800})
      assert has_element?(alice, "#board-size", "60 × 40")

      alice |> element("#ready-button") |> render_click()
      assert has_element?(alice, "#ready-1", "ready")
      assert has_element?(alice, "#ready", "Waiting for Bob")
      refute has_element?(alice, "#ready-button")
      assert has_element?(bob, "#ready-2", "not ready yet")

      bob |> element("#ready-button") |> render_click()
      assert has_element?(bob, "#turn", "your turn")
      assert_push_event(bob, "five", %{width: 60, height: 40, myTurn: "red"})
    end

    test "spectators see the ready step without a Ready button" do
      id = create_game()
      {:ok, _alice, _} = live(tab("tab-alice"), ~p"/five/#{id}")
      {:ok, bob, _} = live(tab("tab-bob"), ~p"/five/#{id}")
      bob |> form("#join-form", %{name: "Bob", colour: "red"}) |> render_submit()

      {:ok, carol, _} = live(tab("tab-carol"), ~p"/five/#{id}")
      assert has_element?(carol, "#ready")
      refute has_element?(carol, "#ready-button")
    end

    test "the board can be focused for keyboard play (#026)" do
      {_id, _alice, bob} = start_game()
      assert has_element?(bob, ~s(#five-board[tabindex="0"][aria-label*="arrow keys"]))
    end

    test "the turn timer counts down from 100 s (#033)" do
      {_id, alice, bob} = start_game()
      assert has_element?(bob, "#turn-timer[phx-hook=Countdown]", "100 s")
      assert has_element?(alice, "#turn-timer[data-ends-in]")
    end

    test "giving up asks first, then the other player wins (#024)" do
      {_id, alice, bob} = start_game()

      bob |> element("#give-up") |> render_click()
      assert has_element?(bob, "#give-up-dialog", "Really give up?")
      assert has_element?(bob, "#give-up-dialog", "Alice wins the game.")

      bob |> element("#keep-playing") |> render_click()
      refute has_element?(bob, "#give-up-dialog")
      assert has_element?(bob, "#turn", "your turn")

      bob |> element("#give-up") |> render_click()
      bob |> element("#confirm-give-up") |> render_click()
      assert has_element?(bob, "#result h2", "Alice wins")
      assert has_element?(alice, "#result h2", "You win!")
      assert has_element?(alice, "#result", "Bob gave up.")
      refute has_element?(alice, "#give-up")
    end

    test "a rematch starts once both want it; the other player starts (#024)" do
      {_id, alice, bob} = start_game()
      bob |> element("#give-up") |> render_click()
      bob |> element("#confirm-give-up") |> render_click()

      alice |> element("#rematch") |> render_click()
      assert has_element?(alice, "#rematch-status", "Waiting for Bob to accept the rematch.")
      assert has_element?(bob, "#rematch-status", "Alice wants a rematch.")
      refute has_element?(alice, "#rematch")

      bob |> element("#rematch") |> render_click()
      refute has_element?(bob, "#result")
      # Bob started the board this time, so Alice moves first.
      assert has_element?(alice, "#turn", "your turn")
      assert_push_event(alice, "five", %{myTurn: "green", highlight: []})
    end

    test "the other player sees when someone left, with a countdown (#024)" do
      {id, alice, bob} = start_game()
      bob_pid = bob.pid
      ref = Process.monitor(bob_pid)
      GenServer.stop(bob_pid)
      assert_receive {:DOWN, ^ref, _, _, _}

      assert has_element?(alice, "#away-2", "Bob left. Waiting for them:")
      assert has_element?(alice, "#away-timer-2", "100 s")

      {:ok, _bob_again, _} = live(tab("tab-bob"), ~p"/five/#{id}")
      refute has_element?(alice, "#away-2")
    end

    test "the join form starts with the remembered nickname" do
      id = create_game()
      {:ok, bob, _} = live(tab("tab-bob", @big, %{"nickname" => "Bob"}), ~p"/five/#{id}")
      assert has_element?(bob, ~s(#join-form input[name="name"][value="Bob"]))
      assert has_element?(bob, ~s(#join-form[phx-submit*="agol:remember-name"]))
    end

    test "spectators show up as person icons (#029)" do
      {id, alice, _bob} = start_game()
      refute has_element?(alice, "#watchers")

      {:ok, _carol, _} = live(tab("tab-carol"), ~p"/five/#{id}")
      {:ok, _dave, _} = live(tab("tab-dave"), ~p"/five/#{id}")
      assert has_element?(alice, ~s(#watchers[title="2 people watching"]))
      assert alice |> element("#watchers") |> render() |> count_icons() == 2
    end

    test "an unknown game shows a way back to the lobby" do
      {:ok, view, _} = live(tab("tab-alice"), ~p"/five/nope")
      assert has_element?(view, "#not-found", "Game not found")
    end
  end

  describe "watcher icons" do
    test "up to 10 icons, then +n" do
      html = render_component(&AgolWeb.FiveComponents.watchers/1, count: 1)
      assert count_icons(html) == 1
      assert html =~ "1 person watching"

      html = render_component(&AgolWeb.FiveComponents.watchers/1, count: 14)
      assert count_icons(html) == 10
      assert html =~ "+4"

      assert render_component(&AgolWeb.FiveComponents.watchers/1, count: 0) |> String.trim() == ""
    end
  end

  defp count_icons(html), do: length(Regex.scan(~r/tabler-user /, html))
end
