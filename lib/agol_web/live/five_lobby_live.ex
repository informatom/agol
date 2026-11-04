defmodule AgolWeb.FiveLobbyLive do
  @moduledoc """
  Five in a row lobby (backlog #021, #029): create a game (nickname + colour),
  join one of the open games, or watch a running one. A created game also has
  a shareable link.
  """
  use AgolWeb, :live_view

  import AgolWeb.FiveComponents

  alias Agol.FiveInARow.{Colours, Server}

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(Agol.PubSub, Server.lobby_topic())

    params = if connected?(socket), do: get_connect_params(socket), else: %{}

    {:ok,
     assign(socket,
       page_title: "Five in a row",
       player_id: params["player"],
       viewport: params["viewport"],
       # The nickname from the last game in this browser (#024, assets/js/nickname.ts).
       name: remembered_name(params),
       colour: "green",
       error: nil,
       open_games: if(connected?(socket), do: Server.list_open(), else: []),
       running_games: if(connected?(socket), do: Server.list_running(), else: [])
     )}
  end

  @impl true
  def handle_event("change", params, socket) do
    {:noreply,
     assign(socket, name: params["name"] || "", colour: params["colour"] || socket.assigns.colour)}
  end

  def handle_event("create", params, socket) do
    player = %{id: socket.assigns.player_id, name: params["name"] || "", colour: params["colour"]}

    case Server.create(player, socket.assigns.viewport) do
      {:ok, id} -> {:noreply, push_navigate(socket, to: ~p"/five/#{id}")}
      {:error, reason} -> {:noreply, assign(socket, error: error_text(reason))}
    end
  end

  @impl true
  def handle_info(:lobby_changed, socket),
    do:
      {:noreply,
       assign(socket, open_games: Server.list_open(), running_games: Server.list_running())}

  defp error_text(:name_required), do: "Please enter a nickname."
  defp error_text(:colour_not_allowed), do: "Please pick a colour."
  defp error_text(_), do: "Something went wrong, please try again."

  @impl true
  def render(assigns) do
    ~H"""
    <div class="agol-screen min-h-screen bg-base-100 text-base-content flex items-center justify-center p-4">
      <.corner />

      <div class="agol-panel bg-base-100 rounded-box p-6 space-y-6 w-full max-w-lg">
        <div class="space-y-2">
          <h1 class="agol-glow text-xl font-semibold">Five in a row</h1>
          <p class="agol-prompt text-sm">
            Take turns placing one cell next to an existing one (on a side, not diagonally).
            First with five in a row wins.
          </p>
        </div>

        <form
          id="create-form"
          phx-change="change"
          phx-submit={JS.dispatch("agol:remember-name") |> JS.push("create")}
          class="space-y-4"
        >
          <h2 class="font-semibold">New game</h2>
          <label class="block space-y-1">
            <span class="text-sm">Nickname</span>
            <input
              type="text"
              name="name"
              value={@name}
              maxlength="20"
              autocomplete="nickname"
              class="input input-sm w-full"
            />
          </label>
          <div class="space-y-1">
            <span class="text-sm">Your colour</span>
            <.colour_picker colours={Colours.all()} selected={@colour} />
          </div>
          <p :if={@error} id="create-error" class="text-error text-sm">{@error}</p>
          <button type="submit" class="btn btn-primary">
            <.icon name="tabler-plus" class="size-4" /> Create game
          </button>
        </form>

        <section id="open-games" class="space-y-2">
          <h2 class="font-semibold">Open games</h2>
          <p :if={@open_games == []} class="agol-prompt text-sm opacity-75">
            No open games yet. Create one and share its link.
          </p>
          <ul class="space-y-1">
            <li
              :for={game <- @open_games}
              id={"open-#{game.id}"}
              class="flex items-center justify-between gap-2 rounded-box border border-base-300 px-3 py-2"
            >
              <span><.swatch colour={game.players[1].colour} /> {game.players[1].name}</span>
              <.link navigate={~p"/five/#{game.id}"} class="btn btn-sm btn-outline">Join</.link>
            </li>
          </ul>
        </section>

        <section :if={@running_games != []} id="running-games" class="space-y-2">
          <h2 class="font-semibold">Running games</h2>
          <ul class="space-y-1">
            <li
              :for={game <- @running_games}
              id={"running-#{game.id}"}
              class="flex items-center justify-between gap-2 rounded-box border border-base-300 px-3 py-2"
            >
              <span>
                <.swatch colour={game.players[1].colour} /> {game.players[1].name} vs
                <.swatch colour={game.players[2].colour} /> {game.players[2].name}
                <span :if={game.status == :ready} class="text-sm opacity-75">· getting ready</span>
              </span>
              <.link navigate={~p"/five/#{game.id}"} class="btn btn-sm btn-outline">
                <.icon name="tabler-eye" class="size-4" /> Watch
              </.link>
            </li>
          </ul>
        </section>
      </div>

      <Layouts.flash_group flash={@flash} />
    </div>
    """
  end
end
