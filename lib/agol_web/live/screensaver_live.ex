defmodule AgolWeb.ScreensaverLive do
  @moduledoc """
  The screensaver (backlog #002): picks a pattern from the library, lets it
  run, and asks for the next mode once the board stalls (#014). The viewer can
  also open the same dialog at any time with the button next to the theme
  switcher; the board keeps running meanwhile. Every visit starts with that
  dialog open over a board of random cells, so new users see what agol offers
  (#034); Five in a row comes first and is preselected.

  The board fills the viewer's window (#001). The browser sends its size when
  it connects and again after a resize; a new size applies to the next game.
  """
  use AgolWeb, :live_view

  alias Agol.Life.BoardSize
  alias Agol.Screensaver.Game

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(
        board: board_assign(nil),
        viewport: if(connected?(socket), do: get_connect_params(socket)["viewport"]),
        game: nil,
        topic: nil,
        pattern: nil,
        generation: 0,
        live: 0,
        stalled: nil,
        menu: false,
        detection: true,
        modes: Agol.Modes.list(),
        patterns: [],
        next: %{mode: "five_in_a_row", pattern: ""}
      )
      |> assign(page_title: "Screensaver")

    socket =
      if connected?(socket),
        do:
          socket
          |> assign(patterns: load_patterns())
          |> start_game(first_pattern())
          |> assign(menu: true),
        else: socket

    {:ok, socket}
  end

  @impl true
  # The dialog remembers the last choice, so it opens with it next time.
  def handle_event("select_next", params, socket) do
    {:noreply, assign(socket, next: next_choice(params, socket.assigns.next))}
  end

  def handle_event("start_next", params, socket) do
    next = next_choice(params, socket.assigns.next)

    case Agol.Modes.available(next.mode) do
      %{id: "screensaver"} -> {:noreply, socket |> assign(next: next) |> start_game()}
      %{id: "five_in_a_row"} -> {:noreply, push_navigate(socket, to: ~p"/five")}
      nil -> {:noreply, assign(socket, next: next)}
    end
  end

  def handle_event("viewport", viewport, socket),
    do: {:noreply, assign(socket, viewport: viewport)}

  def handle_event("continue", _params, socket) do
    :ok = Game.continue(socket.assigns.game)
    {:noreply, assign(socket, stalled: nil, menu: false, detection: false)}
  end

  def handle_event("open_menu", _params, socket),
    do: {:noreply, assign(socket, menu: true, patterns: load_patterns())}

  # Only the menu can be closed; a stalled board needs a choice.
  def handle_event("close_menu", _params, socket), do: {:noreply, assign(socket, menu: false)}

  @impl true
  def handle_info({:generation, %{generation: generation, board: board, live: live}}, socket) do
    {:noreply,
     socket
     |> assign(generation: generation, live: live)
     |> push_event("board", %{
       cells: Base.encode64(board.cells),
       width: board.width,
       height: board.height,
       generation: generation
     })}
  end

  # Reload the library when the dialog opens, so new patterns show up.
  def handle_info({:stalled, stall}, socket),
    do: {:noreply, assign(socket, stalled: stall, patterns: load_patterns())}

  # The first game of a visit: config `:screensaver, :first_pattern` (#034).
  defp first_pattern, do: Application.fetch_env!(:agol, :screensaver)[:first_pattern] || ""

  defp start_game(socket, pattern_name \\ nil) do
    if socket.assigns.topic, do: Phoenix.PubSub.unsubscribe(Agol.PubSub, socket.assigns.topic)
    if socket.assigns.game, do: Game.stop(socket.assigns.game)

    id = System.unique_integer([:positive])
    pattern = pick_pattern(socket.assigns.patterns, pattern_name || socket.assigns.next.pattern)
    board = board_assign(socket.assigns.viewport)
    :ok = Phoenix.PubSub.subscribe(Agol.PubSub, Game.topic(id))

    opts =
      Keyword.merge(
        [id: id, pattern: pattern, viewer: self(), width: board.width, height: board.height],
        Application.get_env(:agol, :screensaver_game, [])
      )

    {:ok, game} = Game.start(opts)

    assign(socket,
      board: board,
      game: game,
      topic: Game.topic(id),
      pattern: pattern.name,
      generation: 0,
      stalled: nil,
      menu: false,
      detection: true
    )
  end

  defp board_assign(viewport) do
    config = Application.fetch_env!(:agol, :board)
    {width, height} = BoardSize.fit(viewport, config)
    %{width: width, height: height, cell_size: config[:cell_size]}
  end

  defp load_patterns, do: Enum.sort_by(Agol.Patterns.list_patterns!(), & &1.name)

  defp next_choice(params, current) do
    %{
      mode: Map.get(params, "mode", current.mode),
      pattern: Map.get(params, "pattern", current.pattern)
    }
  end

  # The chosen pattern, or a random pick from the library (#012) for "".
  # Falls back to a random board if the library hasn't been seeded yet.
  defp pick_pattern([], _name), do: %{name: "Random", kind: :random}

  defp pick_pattern(patterns, name) do
    Enum.find(patterns, &(&1.name == name)) || Enum.random(patterns)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="agol-screen h-dvh overflow-hidden bg-base-100 text-base-content flex items-center justify-center">
      <div class="relative">
        <canvas
          id="board"
          phx-hook="Board"
          phx-update="ignore"
          data-width={@board.width}
          data-height={@board.height}
          data-cell-size={@board.cell_size}
          width={@board.width * @board.cell_size}
          height={@board.height * @board.cell_size}
          class="agol-board block"
        ></canvas>

        <div
          id="status"
          class="agol-panel agol-glow absolute top-3 left-3 max-w-[calc(100%-11rem)] text-base bg-base-100 text-base-content px-4 py-2 rounded-box"
        >
          <span :if={@pattern} class="agol-prompt">
            {@pattern} · generation {@generation} · {@live} cells
            <span :if={!@detection} id="detection-off"> · stall detection off</span>
          </span>
        </div>

        <div class="absolute top-2 right-2 flex items-center gap-2">
          <button
            id="open-menu"
            type="button"
            class="agol-glow flex p-2 rounded-full border border-base-300 bg-base-200 cursor-pointer hover:border-primary"
            phx-click="open_menu"
            title="Choose a pattern"
            aria-label="Choose a pattern"
          >
            <.icon name="tabler-layout-grid" class="size-4" />
          </button>
          <div class="w-28">
            <Layouts.theme_toggle />
          </div>
        </div>

        <div
          :if={@stalled || @menu}
          id="next-mode"
          class="fixed inset-0 z-10 flex items-center justify-center p-4 bg-base-100/60"
          phx-window-keydown={!@stalled && "close_menu"}
          phx-key="Escape"
        >
          <div class="agol-panel bg-base-100 text-base-content rounded-box p-4 sm:p-6 space-y-4 w-full max-w-lg max-h-full overflow-y-auto">
            <%= if @stalled do %>
              <h2 class="agol-glow text-lg font-semibold">The board stalled</h2>
              <p class="agol-prompt">
                {@stalled.pattern} {stall_text(@stalled.reason)} after {generations(
                  @stalled.generation
                )}.
              </p>
            <% else %>
              <h2 class="agol-glow text-lg font-semibold">Pick Another Game of Life</h2>
              <p class="agol-prompt">
                {@pattern} is running, generation {@generation}.
              </p>
            <% end %>
            <p class="agol-prompt agol-cursor">Choose the next mode:</p>

            <form
              id="next-mode-form"
              phx-change="select_next"
              phx-submit="start_next"
              class="space-y-4"
            >
              <fieldset class="space-y-2">
                <legend class="sr-only">Mode</legend>
                <div
                  :for={mode <- @modes}
                  id={"mode-#{mode.id}"}
                  class={[
                    "rounded-box border border-base-300 p-3",
                    mode.available && "hover:border-primary",
                    !mode.available && "opacity-50"
                  ]}
                >
                  <label class={["flex gap-3 items-start", mode.available && "cursor-pointer"]}>
                    <input
                      type="radio"
                      name="mode"
                      value={mode.id}
                      checked={@next.mode == mode.id}
                      disabled={!mode.available}
                      class="radio radio-primary radio-sm mt-1"
                    />
                    <span class="flex-1 space-y-1">
                      <span class="block font-semibold">
                        {mode.name}
                        <span :if={!mode.available} class="text-xs font-normal">(coming soon)</span>
                      </span>
                      <span class="block text-sm opacity-75">{mode.description}</span>
                    </span>
                  </label>

                  <div
                    :if={mode.id == "screensaver" and @next.mode == "screensaver"}
                    id="next-pattern"
                    role="radiogroup"
                    aria-label="Starting pattern"
                    class="grid grid-cols-2 sm:grid-cols-3 gap-1 mt-3 ml-7"
                  >
                    <label
                      :for={{value, label} <- pattern_options(@patterns)}
                      class="agol-chip [overflow-wrap:anywhere] cursor-pointer rounded-field border border-base-300 px-2 py-1 text-xs text-center hover:border-primary has-checked:bg-primary has-checked:text-primary-content has-checked:border-primary has-focus-visible:outline-2 has-focus-visible:outline-primary"
                    >
                      <input
                        type="radio"
                        name="pattern"
                        value={value}
                        checked={@next.pattern == value}
                        class="sr-only"
                      />
                      {label}
                    </label>
                  </div>
                </div>
              </fieldset>

              <div class="flex flex-wrap gap-2">
                <button id="start-next" type="submit" class="btn btn-primary">
                  <.icon name="tabler-player-play" class="size-4" /> Start
                </button>
                <button
                  :if={@stalled && @stalled.reason != :empty}
                  id="continue-anyway"
                  type="button"
                  class="btn btn-outline"
                  phx-click="continue"
                >
                  <.icon name="tabler-player-track-next" class="size-4" /> Continue anyway
                </button>
                <button
                  :if={!@stalled}
                  id="close-menu"
                  type="button"
                  class="btn btn-outline"
                  phx-click="close_menu"
                >
                  <.icon name="tabler-x" class="size-4" /> Keep watching
                </button>
              </div>
            </form>
          </div>
        </div>
      </div>

      <Layouts.flash_group flash={@flash} />
    </div>
    """
  end

  # "" = random pick from the library; the library's own random entry is "Random cells".
  defp pattern_options(patterns) do
    [{"", "Random pick"} | Enum.map(patterns, &{&1.name, pattern_label(&1)})]
  end

  defp pattern_label(%{kind: :random}), do: "Random cells"
  defp pattern_label(pattern), do: pattern.name

  defp generations(1), do: "1 generation"
  defp generations(n), do: "#{n} generations"

  defp stall_text(:empty), do: "died out"
  defp stall_text({:repeat, 1}), do: "stopped changing"
  defp stall_text({:repeat, period}), do: "started repeating every #{period} generations"
  defp stall_text(:flat_population), do: "kept an almost constant number of live cells"
end
