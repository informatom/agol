defmodule AgolWeb.FiveGameLive do
  @moduledoc """
  One Five in a row game (backlog #020–#024, #033): waiting with a share link,
  joining (nickname + contrasting colour), getting ready (live board size),
  playing on the board with a turn timer, giving up, the result and a rematch.
  Visitors who aren't one of the two players watch.

  The window size is pushed by the `Viewport` hook on this page; countdowns
  are ticked in the browser by the `Countdown` hook.
  """
  use AgolWeb, :live_view

  import AgolWeb.FiveComponents

  alias Agol.FiveInARow.{Colours, Rules, Server}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    socket =
      assign(socket,
        id: id,
        page_title: "Five in a row",
        game: nil,
        seat: nil,
        error: nil,
        confirm_give_up: false
      )

    if connected?(socket) do
      params = get_connect_params(socket)

      socket =
        assign(socket,
          player_id: params["player"],
          viewport: params["viewport"],
          nickname: remembered_name(params)
        )

      case Server.watch(id, params["player"]) do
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

  # From the Viewport hook; only counts while the board size isn't fixed yet.
  def handle_event("viewport", viewport, socket) do
    _ = Server.viewport(socket.assigns.id, socket.assigns.player_id, viewport)
    {:noreply, assign(socket, viewport: viewport)}
  end

  def handle_event("ready", _params, socket) do
    _ = Server.ready(socket.assigns.id, socket.assigns.player_id)
    {:noreply, socket}
  end

  def handle_event("ask_give_up", _params, socket),
    do: {:noreply, assign(socket, confirm_give_up: true)}

  def handle_event("cancel_give_up", _params, socket),
    do: {:noreply, assign(socket, confirm_give_up: false)}

  def handle_event("give_up", _params, socket) do
    _ = Server.give_up(socket.assigns.id, socket.assigns.player_id)
    {:noreply, assign(socket, confirm_give_up: false)}
  end

  def handle_event("rematch", _params, socket) do
    _ = Server.rematch(socket.assigns.id, socket.assigns.player_id)
    {:noreply, socket}
  end

  @impl true
  def handle_info({:five, game}, socket) do
    # Only redraw the board when it changed, not for watchers coming and going.
    old = socket.assigns.game
    socket = assign_game(socket, game)

    changed? =
      not is_map(old) or old.rules != game.rules or old.status != game.status

    socket = if changed?, do: push_board(socket), else: socket
    socket = if game.status != :playing, do: assign(socket, confirm_give_up: false), else: socket
    {:noreply, socket}
  end

  def handle_info(:push, socket), do: {:noreply, push_board(socket)}

  defp assign_game(socket, game),
    do: assign(socket, game: game, seat: Server.seat(game, socket.assigns.player_id))

  defp assign_join_defaults(socket) do
    colour =
      case socket.assigns.game.players do
        %{1 => p1} -> hd(Colours.allowed_against(p1.colour))
        _ -> "red"
      end

    assign(socket, join_name: socket.assigns.nickname, join_colour: colour)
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
      myTurn: my_turn,
      last: last_move(rules)
    })
  end

  defp push_board(socket), do: socket

  defp last_move(%Rules{moves: [{_player, {x, y}} | _], width: width}), do: y * width + x
  defp last_move(_rules), do: nil

  defp error_text(:name_required), do: "Please enter a nickname."
  defp error_text(:colour_not_allowed), do: "Please pick one of the colours shown."
  defp error_text(:full), do: "Someone else was faster: this game is full."
  defp error_text(:already_joined), do: "You are already in this game."
  defp error_text(_), do: "Something went wrong, please try again."

  defp seconds_left(nil), do: 0
  defp seconds_left(deadline), do: max(0, ceil((deadline - Server.now()) / 1000))

  @impl true
  def render(assigns) do
    ~H"""
    <div
      id="five-game"
      phx-hook="Viewport"
      class="agol-screen h-screen overflow-hidden bg-base-100 text-base-content flex items-center justify-center p-4"
    >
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
      phx-submit={JS.dispatch("agol:remember-name") |> JS.push("join")}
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

  defp render_state(%{game: %{status: :ready}} = assigns) do
    assigns = assign(assigns, players: assigns.game.players, size: assigns.game.size)

    ~H"""
    <div id="ready" class="agol-panel bg-base-100 rounded-box p-6 space-y-4 w-full max-w-lg">
      <h1 class="agol-glow text-lg font-semibold">Get ready</h1>
      <p class="agol-prompt">
        The board fits both windows: <span id="board-size">{elem(@size, 0)} × {elem(@size, 1)}</span>
        cells. Resize your window to change it; it is fixed once both players are ready.
      </p>
      <ul class="space-y-1">
        <li
          :for={seat <- [1, 2]}
          id={"ready-#{seat}"}
          class="flex items-center justify-between gap-2 rounded-box border border-base-300 px-3 py-2"
        >
          <span><.swatch colour={@players[seat].colour} /> {player_label(@players[seat], seat, @seat)}</span>
          <span :if={seat in @game.ready} class="text-sm">
            <.icon name="tabler-check" class="size-4" /> ready
          </span>
          <span :if={seat not in @game.ready} class="text-sm opacity-75">not ready yet</span>
        </li>
      </ul>
      <button
        :if={@seat && @seat not in @game.ready}
        id="ready-button"
        type="button"
        class="btn btn-primary"
        phx-click="ready"
      >
        <.icon name="tabler-player-play" class="size-4" /> Ready
      </button>
      <p :if={@seat && @seat in @game.ready} class="agol-prompt agol-cursor text-sm">
        Waiting for {@players[other_seat(@seat)].name}
      </p>
      <.watchers count={@game.watchers} />
    </div>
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
        tabindex="0"
        aria-label="Board: arrow keys move the cursor, Enter places a cell"
        class="agol-board block max-w-full max-h-[calc(100vh-2rem)] touch-manipulation focus-visible:outline-2 focus-visible:outline-primary"
      ></canvas>

      <div
        id="status"
        class="agol-panel agol-glow absolute top-3 left-3 text-base bg-base-100 text-base-content px-4 py-2 rounded-box"
      >
        <span class="agol-prompt">
          <.swatch colour={@players[1].colour} /> {player_label(@players[1], 1, @seat)} vs
          <.swatch colour={@players[2].colour} /> {player_label(@players[2], 2, @seat)} ·
          <span id="turn">{turn_text(@game, @seat)}</span>
          <span :if={@game.status == :playing}>
            · <.countdown id="turn-timer" deadline={@game.turn_deadline} />
          </span>
        </span>
      </div>

      <div class="absolute bottom-3 right-3">
        <.watchers count={@game.watchers} class="agol-panel bg-base-100 px-3 py-1 rounded-box" />
      </div>

      <button
        :if={@game.status == :playing and @seat}
        id="give-up"
        type="button"
        class="agol-panel absolute bottom-3 left-3 btn btn-sm btn-outline bg-base-100"
        phx-click="ask_give_up"
      >
        <.icon name="tabler-flag" class="size-4" /> Give up
      </button>

      <div
        :for={{seat, deadline} <- @game.away}
        :if={@game.status == :playing}
        id={"away-#{seat}"}
        class="agol-panel absolute top-16 left-3 bg-base-100 text-base-content px-4 py-2 rounded-box text-sm"
      >
        <span class="agol-prompt">
          {away_text(@players[seat], seat, @seat)}
          <.countdown id={"away-timer-#{seat}"} deadline={deadline} />
        </span>
      </div>

      <div
        :if={@confirm_give_up}
        id="give-up-dialog"
        class="absolute inset-0 flex items-center justify-center bg-base-100/60"
        phx-window-keydown="cancel_give_up"
        phx-key="Escape"
      >
        <div
          role="dialog"
          aria-labelledby="give-up-title"
          class="agol-panel bg-base-100 text-base-content rounded-box p-6 space-y-4 max-w-md"
        >
          <h2 id="give-up-title" class="agol-glow text-lg font-semibold">Really give up?</h2>
          <p class="agol-prompt">{@players[other_seat(@seat)].name} wins the game.</p>
          <div class="flex flex-wrap gap-2">
            <button id="confirm-give-up" type="button" class="btn btn-primary" phx-click="give_up">
              <.icon name="tabler-flag" class="size-4" /> Give up
            </button>
            <button
              id="keep-playing"
              type="button"
              class="btn btn-outline"
              phx-click="cancel_give_up"
            >
              Keep playing
            </button>
          </div>
        </div>
      </div>

      <div
        :if={@game.status == :finished}
        id="result"
        class="absolute bottom-4 left-1/2 -translate-x-1/2 w-max max-w-[calc(100%-2rem)]"
      >
        <div class="agol-panel bg-base-100 text-base-content rounded-box p-6 space-y-4 max-w-md">
          <h2 class="agol-glow text-lg font-semibold">{result_title(@game, @seat)}</h2>
          <p class="agol-prompt agol-cursor">{result_text(@game)}</p>
          <p :if={rematch_text(@game, @seat)} id="rematch-status" class="text-sm">
            {rematch_text(@game, @seat)}
          </p>
          <div class="flex flex-wrap gap-2">
            <button
              :if={@seat && @seat not in @game.rematch}
              id="rematch"
              type="button"
              class="btn btn-primary"
              phx-click="rematch"
            >
              <.icon name="tabler-refresh" class="size-4" /> Rematch
            </button>
            <.link
              navigate={~p"/five"}
              class={["btn", if(@seat, do: "btn-outline", else: "btn-primary")]}
            >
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

  defp result_text(%{end_reason: :gave_up, rules: %{status: {:won, winner, _}}} = game),
    do: "#{loser_name(game, winner)} gave up."

  defp result_text(%{end_reason: :timeout, rules: %{status: {:won, winner, _}}} = game),
    do: "#{loser_name(game, winner)} ran out of time."

  defp result_text(%{end_reason: :left, rules: %{status: {:won, winner, _}}} = game),
    do: "#{loser_name(game, winner)} left the game."

  defp result_text(%{rules: %{status: {:won, _, line}, moves: moves}}),
    do: "#{length(line)} in a row after #{length(moves)} cells."

  defp loser_name(game, winner), do: game.players[other_seat(winner)].name

  defp rematch_text(%{rematch: []}, _seat), do: nil

  defp rematch_text(%{rematch: [seat]} = game, seat),
    do: "Waiting for #{game.players[other_seat(seat)].name} to accept the rematch."

  defp rematch_text(%{rematch: [other]} = game, _seat),
    do: "#{game.players[other].name} wants a rematch."

  defp rematch_text(_game, _seat), do: nil

  defp away_text(_player, seat, seat), do: "You were away. Back in time:"
  defp away_text(player, _seat, _viewer), do: "#{player.name} left. Waiting for them:"

  defp other_seat(seat), do: Rules.other(seat)

  attr :id, :string, required: true
  attr :deadline, :integer, default: nil

  # Seconds left until `deadline`; the Countdown hook keeps it ticking.
  defp countdown(assigns) do
    assigns = assign(assigns, seconds: seconds_left(assigns.deadline))

    ~H"""
    <span
      id={@id}
      phx-hook="Countdown"
      data-ends-in={@deadline && @deadline - Server.now()}
      class="tabular-nums"
    >{@seconds} s</span>
    """
  end
end
