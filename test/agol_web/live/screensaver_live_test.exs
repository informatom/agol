defmodule AgolWeb.ScreensaverLiveTest do
  use AgolWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Agol.Screensaver.Game

  setup do
    # Only Diehard in the library, so the random pick is predictable.
    Agol.Patterns.upsert_pattern!(%{
      name: "Diehard",
      kind: :rle,
      rle: File.read!("priv/patterns/diehard.rle")
    })

    :ok
  end

  defp game(view), do: :sys.get_state(view.pid).socket.assigns.game

  test "shows the board canvas and the running pattern", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/")

    assert html =~ ~s(phx-hook="Board")
    assert html =~ ~s(data-width="190")
    assert html =~ ~s(data-height="90")
    assert render(view) =~ "Diehard · generation 0 · 7 cells"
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
    assert byte_size(Base.decode64!(cells)) == 190 * 90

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

  test "the game stops when the page is closed", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    pid = game(view)
    ref = Process.monitor(pid)

    GenServer.stop(view.pid, :normal)
    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
  end
end
