defmodule AgolWeb.ScreensaverLiveTest do
  use AgolWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Agol.Screensaver.Game

  # Only one pattern in the library, so the random pick is predictable.
  # Diehard by default; tag a test with `@tag pattern: :block` for a still life.
  setup tags do
    case Map.get(tags, :pattern, :diehard) do
      :diehard ->
        Agol.Patterns.upsert_pattern!(%{
          name: "Diehard",
          kind: :rle,
          rle: File.read!("priv/patterns/diehard.rle")
        })

      :block ->
        Agol.Patterns.upsert_pattern!(%{name: "Block", kind: :rle, rle: "x = 2, y = 2\n2o$2o!"})
    end

    :ok
  end

  defp game(view), do: :sys.get_state(view.pid).socket.assigns.game

  test "shows the board canvas and the running pattern", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/")

    assert html =~ ~s(phx-hook="Board")
    assert html =~ ~s(data-cell-size="20")
    assert render(view) =~ "Diehard · generation 0 · 7 cells"
  end

  test "fills the viewer's window with 20 px cells", %{conn: conn} do
    conn = put_connect_params(conn, %{"viewport" => %{"width" => 1000, "height" => 610}})
    {:ok, view, _html} = live(conn, ~p"/")

    assert_push_event(view, "board", %{generation: 0, width: 50, height: 30, cells: cells})
    assert byte_size(Base.decode64!(cells)) == 50 * 30
  end

  test "reads the window size as the browser sends it (strings)", %{conn: conn} do
    conn = put_connect_params(conn, %{"viewport" => %{"width" => "1920", "height" => "913"}})
    {:ok, view, _html} = live(conn, ~p"/")

    assert_push_event(view, "board", %{generation: 0, width: 96, height: 45})
  end

  test "without a window size it uses the fallback size", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    assert_push_event(view, "board", %{width: 95, height: 45})
  end

  test "a resized window applies to the next game", %{conn: conn} do
    conn = put_connect_params(conn, %{"viewport" => %{"width" => 1000, "height" => 610}})
    {:ok, view, _html} = live(conn, ~p"/")
    assert_push_event(view, "board", %{generation: 0, width: 50})

    render_hook(view, "viewport", %{"width" => 1600, "height" => 900})
    Game.tick(game(view))
    assert_push_event(view, "board", %{generation: 1, width: 50, height: 30})

    Enum.each(2..130, fn _ -> Game.tick(game(view)) end)
    choose_screensaver(view)
    view |> form("#next-mode-form") |> render_submit()
    assert_push_event(view, "board", %{generation: 0, width: 80, height: 45})
  end

  test "has a paper - system - matrix theme switcher", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    for theme <- ["paper", "system", "matrix"] do
      assert has_element?(view, ~s(#theme-toggle button[data-phx-theme="#{theme}"]))
    end

    assert has_element?(view, "#theme-paper .tabler-sun")
    assert has_element?(view, "#theme-system .tabler-device-desktop")
    assert has_element?(view, "#theme-matrix .tabler-moon")
  end

  test "pushes each generation to the canvas hook", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    assert_push_event(view, "board", %{generation: 0, cells: cells})
    assert byte_size(Base.decode64!(cells)) == 95 * 45

    Game.tick(game(view))
    assert_push_event(view, "board", %{generation: 1})
    assert render(view) =~ "generation 1"
  end

  test "asks for the next mode when the board stalls, then starts again", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    first = game(view)

    Enum.each(1..130, fn _ -> Game.tick(first) end)

    html = render(view)
    assert html =~ "The board stalled"
    assert html =~ "Diehard died out after 130 generations"

    choose_screensaver(view)
    view |> form("#next-mode-form") |> render_submit()

    refute render(view) =~ "The board stalled"
    assert game(view) != first
    assert render(view) =~ "Diehard · generation 0"
  end

  test "an empty board offers no continue anyway", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    Enum.each(1..130, fn _ -> Game.tick(game(view)) end)

    assert render(view) =~ "died out"
    refute has_element?(view, "#continue-anyway")
  end

  @tag pattern: :block
  test "continue anyway keeps the same board running without stall detection", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    pid = game(view)

    assert :stalled = Game.tick(pid)
    assert render(view) =~ "Block stopped changing after 1 generation."

    view |> element("#continue-anyway") |> render_click()

    refute render(view) =~ "The board stalled"
    assert game(view) == pid
    assert has_element?(view, "#detection-off")

    Enum.each(1..5, fn _ -> assert :ok = Game.tick(pid) end)
    assert render(view) =~ "generation 6"
    refute render(view) =~ "The board stalled"
  end

  test "choosing the next mode stops the old game", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    old = game(view)
    ref = Process.monitor(old)
    Enum.each(1..130, fn _ -> Game.tick(old) end)

    choose_screensaver(view)
    view |> form("#next-mode-form") |> render_submit()
    assert_receive {:DOWN, ^ref, :process, ^old, :normal}
    refute has_element?(view, "#detection-off")
  end

  defp stall(view), do: Enum.each(1..130, fn _ -> Game.tick(game(view)) end)

  # Five in a row is preselected; the pattern choice shows once the screensaver is.
  defp choose_screensaver(view),
    do: view |> form("#next-mode-form", %{mode: "screensaver"}) |> render_change()

  test "the stall dialog lists the modes with descriptions", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    stall(view)

    html = render(view)

    assert :binary.match(html, ~s(id="mode-five_in_a_row")) <
             :binary.match(html, ~s(id="mode-screensaver"))

    assert has_element?(view, "#mode-five_in_a_row", "first with five in a row wins")
    assert has_element?(view, ~s(#mode-five_in_a_row input[type=radio][checked]))
    refute has_element?(view, ~s(#mode-five_in_a_row input[type=radio][disabled]))
    assert has_element?(view, "#mode-screensaver", "Watch a pattern evolve on its own.")
    refute has_element?(view, ~s(#mode-screensaver input[type=radio][checked]))
    refute has_element?(view, "#next-pattern")
  end

  test "the screensaver offers Random pick and every library pattern", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    # Added after the start (so the running game is Diehard) and shown anyway.
    Agol.Patterns.upsert_pattern!(%{name: "Random", kind: :random})
    stall(view)

    choose_screensaver(view)
    assert has_element?(view, ~s(#next-pattern input[type=radio][value=""][checked]))
    assert has_element?(view, ~s(#next-pattern input[value="Diehard"]))
    assert has_element?(view, ~s(#next-pattern input[value="Random"]))

    for label <- ["Random pick", "Diehard", "Random cells"] do
      assert has_element?(view, "#next-pattern label", label)
    end

    refute has_element?(view, "select")
  end

  test "starting with a chosen pattern runs that pattern", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    Agol.Patterns.upsert_pattern!(%{name: "Block", kind: :rle, rle: "x = 2, y = 2\n2o$2o!"})
    stall(view)

    choose_screensaver(view)
    view |> form("#next-mode-form", %{mode: "screensaver", pattern: "Block"}) |> render_submit()

    assert render(view) =~ "Block · generation 0 · 4 cells"
  end

  test "the dialog remembers the last choice", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    Agol.Patterns.upsert_pattern!(%{name: "Block", kind: :rle, rle: "x = 2, y = 2\n2o$2o!"})
    stall(view)

    choose_screensaver(view)
    view |> form("#next-mode-form", %{pattern: "Block"}) |> render_change()
    view |> form("#next-mode-form") |> render_submit()
    assert Game.tick(game(view)) == :stalled

    assert has_element?(view, ~s(#next-pattern input[value="Block"][checked]))
  end

  test "choosing Five in a row goes to its lobby", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    stall(view)

    assert {:error, {:live_redirect, %{to: "/five"}}} =
             view |> form("#next-mode-form", %{mode: "five_in_a_row"}) |> render_submit()
  end

  test "an unavailable mode can't be started", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    first = game(view)
    stall(view)

    render_submit(view, "start_next", %{"mode" => "no_such_mode"})
    assert game(view) == first
    assert render(view) =~ "The board stalled"
  end

  describe "the pattern menu (not stalled)" do
    test "every visit starts with the dialog open over the running board", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")
      assert has_element?(view, "#next-mode h2", "Pick Another Game of Life")
      assert has_element?(view, "#close-menu")

      assert :ok = Game.tick(game(view))
      assert_push_event(view, "board", %{generation: 1})
    end

    test "opens the dialog with its own header while the board keeps running", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")
      Game.tick(game(view))

      view |> element("#open-menu") |> render_click()

      assert has_element?(view, "#next-mode h2", "Pick Another Game of Life")
      assert render(view) =~ "Diehard is running, generation 1."
      refute render(view) =~ "The board stalled"
      refute has_element?(view, "#continue-anyway")
      refute has_element?(view, "#next-pattern")
      choose_screensaver(view)
      assert has_element?(view, "#next-pattern")

      assert :ok = Game.tick(game(view))
      assert_push_event(view, "board", %{generation: 2})
      assert has_element?(view, "#next-mode")
    end

    test "Keep watching and Escape close it without restarting", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")
      pid = game(view)

      view |> element("#open-menu") |> render_click()
      view |> element("#close-menu") |> render_click()
      refute has_element?(view, "#next-mode")

      view |> element("#open-menu") |> render_click()
      render_keydown(view, "close_menu", %{"key" => "Escape"})
      refute has_element?(view, "#next-mode")

      assert game(view) == pid
    end

    test "Start switches to the chosen pattern right away", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")
      old = game(view)
      ref = Process.monitor(old)
      Agol.Patterns.upsert_pattern!(%{name: "Block", kind: :rle, rle: "x = 2, y = 2\n2o$2o!"})

      view |> element("#open-menu") |> render_click()
      choose_screensaver(view)
      view |> form("#next-mode-form", %{mode: "screensaver", pattern: "Block"}) |> render_submit()

      refute has_element?(view, "#next-mode")
      assert render(view) =~ "Block · generation 0 · 4 cells"
      assert_receive {:DOWN, ^ref, :process, ^old, :normal}
    end

    test "a stall while the menu is open shows the stall header", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")
      view |> element("#open-menu") |> render_click()

      stall(view)

      assert has_element?(view, "#next-mode h2", "The board stalled")
      refute has_element?(view, "#close-menu")
    end
  end

  test "the game stops when the page is closed", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    pid = game(view)
    ref = Process.monitor(pid)

    GenServer.stop(view.pid, :normal)
    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
  end
end
