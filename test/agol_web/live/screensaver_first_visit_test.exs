defmodule AgolWeb.ScreensaverFirstVisitTest do
  # Changes the :screensaver config, so not async.
  use AgolWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  setup do
    Agol.Patterns.Seeder.run()
    old = Application.fetch_env!(:agol, :screensaver)

    Application.put_env(
      :agol,
      :screensaver,
      Keyword.put(old, :first_pattern, Agol.Patterns.Seeder.random_name())
    )

    on_exit(fn -> Application.put_env(:agol, :screensaver, old) end)
  end

  test "every visit starts with random cells and the dialog open (#034)", %{conn: conn} do
    for _visit <- 1..3 do
      {:ok, view, _html} = live(conn, ~p"/")
      assert render(view) =~ "Random · generation 0"
      assert has_element?(view, "#next-mode h2", "Pick Another Game of Life")
    end
  end
end
