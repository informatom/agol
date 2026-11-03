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
    view |> element("#mode-screensaver") |> render_click()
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

    view |> element("#mode-screensaver") |> render_click()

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

    view |> element("#mode-screensaver") |> render_click()
    assert_receive {:DOWN, ^ref, :process, ^old, :normal}
    refute has_element?(view, "#detection-off")
  end

  test "the game stops when the page is closed", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    pid = game(view)
    ref = Process.monitor(pid)

    GenServer.stop(view.pid, :normal)
    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
  end
end
