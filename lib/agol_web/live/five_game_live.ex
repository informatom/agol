defmodule AgolWeb.FiveGameLive do
  @moduledoc """
  One Five in a row game (backlog #020–#022): waiting with a share link,
  joining (nickname + contrasting colour), playing on the board, and the result.
  Visitors who aren't one of the two players watch.
  """
  use AgolWeb, :live_view

  import AgolWeb.FiveComponents

  alias Agol.FiveInARow.{Colours, Rules, Server}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    socket = assign(socket, id: id, page_title: "Five in a row", game: nil, seat: nil, error: nil)

    if connected?(socket) do
      params = get_connect_params(socket)
      socket = assign(socket, player_id: params["player"], viewport: params["viewport"])

      case Server.watch(id) do
        {:ok, game} ->
          Phoenix.PubSub.subscribe(Agol.PubSub, Server.topic(id))
          send(self(), :push)
          {:ok, socket |> assign_game(game) |> assign_join_defaults()}

        {:error, :not_found} ->
          {:ok, assign(socket, game: :not_found)}
      end
    else
      {:ok, assign(socket, player_id: nil, viewport: nil)}
    end
  end

  @impl true
  def handle_event("join_change", params, socket) do
    {:noreply,
     assign(socket,
       join_name: params["name"] || "",
       join_colour: params["colour"] || socket.assigns.join_colour
     )}
  end

  def handle_event("join", params, socket) do
    player = %{id: socket.assigns.player_id, name: params["name"] || "", colour: params["colour"]}

    case Server.join(socket.assigns.id, player, socket.assigns.viewport) do
      {:ok, game} -> {:noreply, socket |> assign_game(game) |> push_board()}
      {:error, reason} -> {:noreply, assign(socket, error: error_text(reason))}
    end
  end

  def handle_event("place", %{"x" => x, "y" => y}, socket) when is_integer(x) and is_integer(y) do
    # Illegal moves are simply ignored; the hook only sends legal ones.
    _ = Server.place(socket.assigns.id, socket.assigns.player_id, {x, y})
    {:noreply, socket}
  end

  @impl true
  def handle_info({:five, game}, socket),
    do: {:noreply, socket |> assign_game(game) |> push_board()}

  def handle_info(:push, socket), do: {:noreply, push_board(socket)}

  defp assign_game(socket, game),
    do: assign(socket, game: game, seat: Server.seat(game, socket.assigns.player_id))

  defp assign_join_defaults(socket) do
    colour =
      case socket.assigns.game.players do
        %{1 => p1} -> hd(Colours.allowed_against(p1.colour))
        _ -> "red"
      end

    assign(socket, join_name: "", join_colour: colour)
  end

  defp push_board(%{assigns: %{game: %{rules: %Rules{} = rules} = game, seat: seat}} = socket) do
    highlight =
      case rules.status do
        {:won, _, line} -> for {x, y} <- line, do: y * rules.width + x
        _ -> []
      end

    my_turn =
      if game.status == :playing and seat == rules.turn, do: game.players[seat].colour

    push_event(socket, "five", %{
      cells: Base.encode64(Rules.to_binary(rules)),
      width: rules.width,
      height: rules.height,
      colours: ["", game.players[1].colour, game.players[2].colour],
      highlight: highlight,
      myTurn: my_turn
    })
  end

  defp push_board(socket), do: socket

  defp error_text(:name_required), do: "Please enter a nickname."
  defp error_text(:colour_not_allowed), do: "Please pick one of the colours shown."
  defp error_text(:full), do: "Someone else was faster: this game is full."
  defp error_text(:already_joined), do: "You are already in this game."
  defp error_text(_), do: "Something went wrong, please try again."

  @impl true
  def render(assigns) do
    ~H"""
    <div class="agol-screen h-screen overflow-hidden bg-base-100 text-base-content flex items-center justify-center p-4">
      <.corner />
      {render_state(assigns)}
      <Layouts.flash_group flash={@flash} />
    </div>
    """
  end

  defp render_state(%{game: nil} = assigns) do
    ~H"""
    <div class="agol-panel bg-base-100 rounded-box p-6">
      <p class="agol-prompt agol-cursor">Loading</p>
    </div>
    """
  end

  defp render_state(%{game: :not_found} = assigns) do
    ~H"""
    <div id="not-found" class="agol-panel bg-base-100 rounded-box p-6 space-y-4 max-w-md">
      <h1 class="agol-glow text-lg font-semibold">Game not found</h1>
      <p class="agol-prompt">This game doesn't exist (anymore). Games end when nobody is watching.</p>
      <.link navigate={~p"/five"} class="btn btn-primary">To the lobby</.link>
    </div>
    """
  end

  defp render_state(%{game: %{status: :waiting}, seat: 1} = assigns) do
    ~H"""
    <div id="waiting" class="agol-panel bg-base-100 rounded-box p-6 space-y-4 w-full max-w-lg">
      <h1 class="agol-glow text-lg font-semibold">Waiting for an opponent</h1>
      <p class="agol-prompt">
        Share this link, or wait for someone to join from the lobby.
      </p>
      <div class="flex gap-2">
        <input
          id="share-link"
          type="text"
          readonly
          value={url(~p"/five/#{@id}")}
          class="input input-sm flex-1"
        />
        <button
          id="copy-link"
          type="button"
          class="btn btn-sm btn-outline"
          phx-click={JS.dispatch("agol:copy", to: "#share-link")}
        >
          <.icon name="tabler-copy" class="size-4" /> Copy
        </button>
      </div>
      <p class="agol-cursor text-sm opacity-75">
        You play <.swatch colour={@game.players[1].colour} /> {@game.players[1].name}
      </p>
    </div>
    """
  end

  defp render_state(%{game: %{status: :waiting}} = assigns) do
    ~H"""
    <form
      id="join-form"
      phx-change="join_change"
      phx-submit="join"
      class="agol-panel bg-base-100 rounded-box p-6 space-y-4 w-full max-w-lg"
    >
      <h1 class="agol-glow text-lg font-semibold">Join the game</h1>
      <p class="agol-prompt">
        <.swatch colour={@game.players[1].colour} /> {@game.players[1].name} is waiting for an opponent.
      </p>
      <label class="block space-y-1">
        <span class="text-sm">Nickname</span>
        <input
          type="text"
          name="name"
          value={@join_name}
          maxlength="20"
          autocomplete="nickname"
          class="input input-sm w-full"
        />
      </label>
      <div class="space-y-1">
        <span class="text-sm">Your colour</span>
        <.colour_picker
          colours={Colours.allowed_against(@game.players[1].colour)}
          selected={@join_colour}
        />
      </div>
      <p :if={@error} id="join-error" class="text-error text-sm">{@error}</p>
      <button type="submit" class="btn btn-primary">
        <.icon name="tabler-player-play" class="size-4" /> Join and play
      </button>
    </form>
    """
  end

  defp render_state(assigns) do
    assigns = assign(assigns, rules: assigns.game.rules, players: assigns.game.players)

    ~H"""
    <div class="relative">
      <canvas
        id="five-board"
        phx-hook="Five"
        phx-update="ignore"
        data-width={@rules.width}
        data-height={@rules.height}
        data-cell-size={Application.fetch_env!(:agol, :board)[:cell_size]}
        class="agol-board block max-w-full max-h-[calc(100vh-2rem)]"
      ></canvas>

      <div
        id="status"
        class="agol-panel agol-glow absolute top-3 left-3 text-base bg-base-100 text-base-content px-4 py-2 rounded-box"
      >
        <span class="agol-prompt">
          <.swatch colour={@players[1].colour} /> {player_label(@players[1], 1, @seat)} vs
          <.swatch colour={@players[2].colour} /> {player_label(@players[2], 2, @seat)} ·
          <span id="turn">{turn_text(@game, @seat)}</span>
        </span>
      </div>

      <div
        :if={@game.status == :finished}
        id="result"
        class="absolute bottom-4 left-1/2 -translate-x-1/2 w-max max-w-[calc(100%-2rem)]"
      >
        <div class="agol-panel bg-base-100 text-base-content rounded-box p-6 space-y-4 max-w-md">
          <h2 class="agol-glow text-lg font-semibold">{result_title(@game, @seat)}</h2>
          <p class="agol-prompt agol-cursor">{result_text(@game)}</p>
          <div class="flex flex-wrap gap-2">
            <.link navigate={~p"/five"} class="btn btn-primary">
              <.icon name="tabler-users" class="size-4" /> Back to the lobby
            </.link>
            <.link navigate="/" class="btn btn-outline">
              <.icon name="tabler-player-play" class="size-4" /> Screensaver
            </.link>
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp player_label(player, seat, seat), do: "#{player.name} (you)"
  defp player_label(player, _seat, _viewer), do: player.name

  defp turn_text(%{status: :finished}, _seat), do: "game over"
  defp turn_text(%{rules: %{turn: seat}}, seat), do: "your turn"

  defp turn_text(%{rules: %{turn: turn}, players: players}, _seat),
    do: "#{players[turn].name}'s turn"

  defp result_title(%{rules: %{status: :draw}}, _seat), do: "Draw"
  defp result_title(%{rules: %{status: {:won, seat, _}}}, seat), do: "You win!"

  defp result_title(%{rules: %{status: {:won, winner, _}}, players: players}, _seat),
    do: "#{players[winner].name} wins"

  defp result_text(%{rules: %{status: :draw, moves: moves}}),
    do: "No legal move left after #{length(moves)} cells."

  defp result_text(%{rules: %{status: {:won, _, line}, moves: moves}}),
    do: "#{length(line)} in a row after #{length(moves)} cells."
end
