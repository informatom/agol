defmodule Agol.FiveInARow.Server do
  @moduledoc """
  One running Five in a row game (backlog #020–#022).

  Lifecycle: `:waiting` (player 1 created it) → `:playing` (player 2 joined,
  the board size is fixed to what fits both windows) → `:finished`.

  Players are identified by a per-tab id (see `assets/js/app.js`), so a reload
  keeps your seat. Every change is broadcast as `{:five, game}` on `topic(id)`;
  creating, joining and finishing also notify `lobby_topic/0`.

  Viewers call `watch/1`; the game stops when nobody has watched it for
  `:idle_timeout` ms (config `:five_in_a_row`).
  """
  use GenServer, restart: :temporary

  alias Agol.FiveInARow.{Colours, Rules}
  alias Agol.Life.BoardSize

  @registry Agol.FiveInARow.Registry
  @supervisor Agol.FiveInARow.Supervisor

  @type player :: %{id: String.t(), name: String.t(), colour: String.t()}
  @type game :: %{
          id: String.t(),
          status: :waiting | :playing | :finished,
          players: %{optional(1 | 2) => player()},
          rules: Rules.t() | nil
        }

  def topic(id), do: "five:#{id}"
  def lobby_topic, do: "five:lobby"

  @doc "Creates a game with player 1. Returns `{:ok, id}`."
  def create(player, viewport) do
    with {:ok, player} <- validate_player(player, Colours.all()) do
      id = new_id()

      {:ok, _pid} =
        DynamicSupervisor.start_child(
          @supervisor,
          {__MODULE__, id: id, player: player, viewport: viewport}
        )

      broadcast_lobby()
      {:ok, id}
    end
  end

  @doc "Player 2 joins and the game starts. `{:ok, game}` or `{:error, reason}`."
  def join(id, player, viewport), do: call(id, {:join, player, viewport})

  @doc "Places a cell for the player with `player_id`."
  def place(id, player_id, coord), do: call(id, {:place, player_id, coord})

  @doc "The current game, or `{:error, :not_found}`."
  def get(id), do: call(id, :get)

  @doc "Registers the calling process as a viewer (keeps the game alive)."
  def watch(id), do: call(id, {:watch, self()})

  @doc "Open games (waiting for player 2), newest first."
  def list_open do
    @registry
    |> Registry.select([{{:_, :"$1", :_}, [], [:"$1"]}])
    |> Enum.flat_map(fn pid ->
      case safe_call(pid, :get) do
        {:ok, %{status: :waiting} = game} -> [game]
        _ -> []
      end
    end)
    |> Enum.sort_by(& &1.created_at, {:desc, DateTime})
  end

  @doc "1 or 2 if `player_id` plays in `game`, else nil."
  def seat(game, player_id) do
    Enum.find_value(game.players, fn {seat, p} -> if p.id == player_id, do: seat end)
  end

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: {:via, Registry, {@registry, opts[:id]}})
  end

  # --- Server ---

  @impl true
  def init(opts) do
    state = %{
      id: opts[:id],
      status: :waiting,
      players: %{1 => opts[:player]},
      viewports: %{1 => opts[:viewport]},
      rules: nil,
      created_at: DateTime.utc_now(),
      viewers: MapSet.new(),
      idle_timer: nil
    }

    {:ok, schedule_idle(state)}
  end

  @impl true
  def handle_call(:get, _from, state), do: {:reply, {:ok, public(state)}, state}

  def handle_call({:watch, pid}, _from, state) do
    unless MapSet.member?(state.viewers, pid), do: Process.monitor(pid)
    state = %{cancel_idle(state) | viewers: MapSet.put(state.viewers, pid)}
    {:reply, {:ok, public(state)}, state}
  end

  def handle_call({:join, player, viewport}, _from, %{status: :waiting} = state) do
    allowed = Colours.allowed_against(state.players[1].colour)

    if seat(state, player[:id]),
      do: {:reply, {:error, :already_joined}, state},
      else: do_join(state, player, viewport, allowed)
  end

  def handle_call({:join, _player, _viewport}, _from, state), do: {:reply, {:error, :full}, state}

  def handle_call({:place, player_id, coord}, _from, %{status: :playing} = state) do
    with {:ok, seat} <- find_seat(state, player_id),
         {:ok, rules} <- Rules.place(state.rules, seat, coord) do
      status = if rules.status == :playing, do: :playing, else: :finished
      state = %{state | rules: rules, status: status}
      broadcast(state)
      if status == :finished, do: broadcast_lobby()
      {:reply, {:ok, public(state)}, state}
    else
      {:error, reason} -> {:reply, {:error, reason}, state}
    end
  end

  def handle_call({:place, _player_id, _coord}, _from, state),
    do: {:reply, {:error, :not_playing}, state}

  @impl true
  def handle_info({:DOWN, _ref, :process, pid, _reason}, state) do
    state = %{state | viewers: MapSet.delete(state.viewers, pid)}
    {:noreply, if(MapSet.size(state.viewers) == 0, do: schedule_idle(state), else: state)}
  end

  def handle_info(:idle, %{viewers: viewers} = state) do
    if MapSet.size(viewers) == 0 do
      {:stop, :normal, state}
    else
      {:noreply, %{state | idle_timer: nil}}
    end
  end

  @impl true
  def terminate(_reason, _state), do: broadcast_lobby()

  defp do_join(state, player, viewport, allowed) do
    with {:ok, player} <- validate_player(player, allowed) do
      config = Application.fetch_env!(:agol, :board)
      {width, height} = common_size([state.viewports[1], viewport], config)

      state = %{
        state
        | status: :playing,
          players: Map.put(state.players, 2, player),
          viewports: Map.put(state.viewports, 2, viewport),
          rules: Rules.new(width, height)
      }

      broadcast(state)
      broadcast_lobby()
      {:reply, {:ok, public(state)}, state}
    else
      error -> {:reply, error, state}
    end
  end

  # The board both players can see in full (#022): the smaller width and height.
  defp common_size(viewports, config) do
    viewports
    |> Enum.map(&BoardSize.fit(&1, config))
    |> Enum.reduce(fn {w, h}, {mw, mh} -> {min(w, mw), min(h, mh)} end)
  end

  defp validate_player(player, allowed) do
    name = player |> Map.get(:name, "") |> to_string() |> String.trim() |> String.slice(0, 20)
    colour = Map.get(player, :colour)

    cond do
      not is_binary(player[:id]) or player[:id] == "" -> {:error, :no_player_id}
      colour not in allowed -> {:error, :colour_not_allowed}
      name == "" -> {:error, :name_required}
      true -> {:ok, %{id: player.id, name: name, colour: colour}}
    end
  end

  defp find_seat(state, player_id) do
    case seat(state, player_id) do
      nil -> {:error, :not_a_player}
      seat -> {:ok, seat}
    end
  end

  defp public(state), do: Map.take(state, [:id, :status, :players, :rules, :created_at])

  defp schedule_idle(state) do
    state = cancel_idle(state)
    timeout = Application.fetch_env!(:agol, :five_in_a_row)[:idle_timeout]
    %{state | idle_timer: Process.send_after(self(), :idle, timeout)}
  end

  defp cancel_idle(%{idle_timer: nil} = state), do: state

  defp cancel_idle(state) do
    Process.cancel_timer(state.idle_timer)
    %{state | idle_timer: nil}
  end

  defp broadcast(state),
    do: Phoenix.PubSub.broadcast(Agol.PubSub, topic(state.id), {:five, public(state)})

  defp broadcast_lobby, do: Phoenix.PubSub.broadcast(Agol.PubSub, lobby_topic(), :lobby_changed)

  defp call(id, message) do
    case Registry.lookup(@registry, id) do
      [{pid, _}] -> safe_call(pid, message)
      [] -> {:error, :not_found}
    end
  end

  defp safe_call(pid, message) do
    GenServer.call(pid, message)
  catch
    :exit, _ -> {:error, :not_found}
  end

  defp new_id, do: :crypto.strong_rand_bytes(6) |> Base.url_encode64(padding: false)
end
