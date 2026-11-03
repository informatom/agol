defmodule AgolWeb.ScreensaverLive do
  @moduledoc """
  The screensaver (backlog #002): picks a pattern from the library, lets it
  run, and asks for the next mode once the board stalls (#014).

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
        detection: true
      )
      |> assign(page_title: "Screensaver")

    {:ok, if(connected?(socket), do: start_game(socket), else: socket)}
  end

  @impl true
  def handle_event("next_mode", %{"mode" => "screensaver"}, socket) do
    {:noreply, start_game(socket)}
  end

  def handle_event("viewport", viewport, socket),
    do: {:noreply, assign(socket, viewport: viewport)}

  def handle_event("continue", _params, socket) do
    :ok = Game.continue(socket.assigns.game)
    {:noreply, assign(socket, stalled: nil, detection: false)}
  end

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

  def handle_info({:stalled, stall}, socket), do: {:noreply, assign(socket, stalled: stall)}

  defp start_game(socket) do
    if socket.assigns.topic, do: Phoenix.PubSub.unsubscribe(Agol.PubSub, socket.assigns.topic)
    if socket.assigns.game, do: Game.stop(socket.assigns.game)

    id = System.unique_integer([:positive])
    pattern = pick_pattern()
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
      detection: true
    )
  end

  defp board_assign(viewport) do
    config = Application.fetch_env!(:agol, :board)
    {width, height} = BoardSize.fit(viewport, config)
    %{width: width, height: height, cell_size: config[:cell_size]}
  end

  # A random pick from the library (#012). Falls back to a random board if
  # the library hasn't been seeded yet.
  defp pick_pattern do
    case Agol.Patterns.list_patterns!() do
      [] -> %{name: "Random", kind: :random}
      patterns -> Enum.random(patterns)
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="agol-screen min-h-screen bg-base-100 text-base-content flex items-center justify-center">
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
          class="agol-glow absolute top-2 left-2 text-xs bg-base-100/80 px-2 py-1 rounded-box"
        >
          <span :if={@pattern} class="agol-prompt">
            {@pattern} · generation {@generation} · {@live} cells
            <span :if={!@detection} id="detection-off"> · stall detection off</span>
          </span>
        </div>

        <div class="absolute top-2 right-2 w-28">
          <Layouts.theme_toggle />
        </div>

        <div
          :if={@stalled}
          id="next-mode"
          class="absolute inset-0 flex items-center justify-center bg-base-100/60"
        >
          <div class="agol-panel bg-base-100 text-base-content rounded-box p-6 space-y-4 max-w-md">
            <h2 class="agol-glow text-lg font-semibold">The board stalled</h2>
            <p class="agol-prompt">
              {@stalled.pattern} {stall_text(@stalled.reason)} after {generations(@stalled.generation)}.
            </p>
            <p class="agol-prompt agol-cursor">Choose the next mode:</p>
            <div class="flex flex-col gap-2">
              <button
                id="mode-screensaver"
                class="btn btn-primary"
                phx-click="next_mode"
                phx-value-mode="screensaver"
              >
                <.icon name="tabler-player-play" class="size-4" /> Screensaver
              </button>
              <button
                :if={@stalled.reason != :empty}
                id="continue-anyway"
                class="btn btn-outline"
                phx-click="continue"
              >
                <.icon name="tabler-player-track-next" class="size-4" /> Continue anyway
              </button>
              <button class="btn" disabled>
                <.icon name="tabler-users" class="size-4" /> Two-colour placement (coming soon)
              </button>
            </div>
          </div>
        </div>
      </div>

      <Layouts.flash_group flash={@flash} />
    </div>
    """
  end

  defp generations(1), do: "1 generation"
  defp generations(n), do: "#{n} generations"

  defp stall_text(:empty), do: "died out"
  defp stall_text({:repeat, 1}), do: "stopped changing"
  defp stall_text({:repeat, period}), do: "started repeating every #{period} generations"
  defp stall_text(:flat_population), do: "kept an almost constant number of live cells"
end
