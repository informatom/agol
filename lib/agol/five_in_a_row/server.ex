defmodule Agol.FiveInARow.Server do
  @moduledoc """
  One running Five in a row game (backlog #020–#024, #029, #033).

  Lifecycle:

    * `:waiting` – player 1 created it and waits for an opponent.
    * `:ready` – player 2 joined. Both see the board size that fits both
      windows, updated live as either window is resized (#022). It is fixed
      once both players pressed Ready.
    * `:playing` – turns of at most `:turn_timeout` ms each (#033).
    * `:finished` – five in a row, a draw, or a forfeit: a player gave up, ran
      out of time, or left for longer than `:leave_timeout` ms (#024). Both
      players can ask for a rematch on the same board; the player who didn't
      start last time starts.

  Players are identified by a per-tab id (see `assets/js/player.ts`), so a
  reload keeps your seat. Every change is broadcast as `{:five, game}` on
  `topic(id)`; creating, joining, starting and finishing also notify
  `lobby_topic/0`.

  Viewers call `watch/2` with their player id. The game stops when nobody has
  watched it for `:idle_timeout` ms. All timeouts: config `:five_in_a_row`.
  """
  use GenServer, restart: :temporary

  alias Agol.FiveInARow.{Colours, Rules}
  alias Agol.Life.BoardSize

  @registry Agol.FiveInARow.Registry
  @supervisor Agol.FiveInARow.Supervisor

  @type seat :: 1 | 2
  @type player :: %{id: String.t(), name: String.t(), colour: String.t()}
  @type end_reason :: :five | :draw | :gave_up | :timeout | :left
  @type game :: %{
          id: String.t(),
          status: :waiting | :ready | :playing | :finished,
          players: %{optional(seat()) => player()},
          size: {pos_integer(), pos_integer()},
          ready: [seat()],
          rules: Rules.t() | nil,
          end_reason: end_reason() | nil,
          rematch: [seat()],
          turn_deadline: integer() | nil,
          away: %{optional(seat()) => integer()},
          watchers: non_neg_integer(),
          created_at: DateTime.t()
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

  @doc "Player 2 joins; both get ready (#022). `{:ok, game}` or `{:error, reason}`."
  def join(id, player, viewport), do: call(id, {:join, player, viewport})

  @doc "A player's window changed size; counts until the board size is fixed."
  def viewport(id, player_id, viewport), do: call(id, {:viewport, player_id, viewport})

  @doc "A player is ready; the game starts once both are."
  def ready(id, player_id), do: call(id, {:ready, player_id})

  @doc "Places a cell for the player with `player_id`."
  def place(id, player_id, coord), do: call(id, {:place, player_id, coord})

  @doc "The player gives up; the other player wins."
  def give_up(id, player_id), do: call(id, {:give_up, player_id})

  @doc "The player wants a rematch; it starts once both do."
  def rematch(id, player_id), do: call(id, {:rematch, player_id})

  @doc "The current game, or `{:error, :not_found}`."
  def get(id), do: call(id, :get)

  @doc """
  Registers the calling process as a viewer with `player_id` (keeps the game
  alive). A player without any viewer process counts as away (#024).
  """
  def watch(id, player_id \\ nil), do: call(id, {:watch, self(), player_id})

  @doc "Open games (waiting for player 2), newest first."
  def list_open, do: list([:waiting])

  @doc "Running games (getting ready or playing), newest first; for spectators (#029)."
  def list_running, do: list([:ready, :playing])

  defp list(statuses) do
    @registry
    |> Registry.select([{{:_, :"$1", :_}, [], [:"$1"]}])
    |> Enum.flat_map(fn pid ->
      case safe_call(pid, :get) do
        {:ok, %{status: status} = game} -> if status in statuses, do: [game], else: []
        _ -> []
      end
    end)
    |> Enum.sort_by(& &1.created_at, {:desc, DateTime})
  end

  @doc "1 or 2 if `player_id` plays in `game`, else nil."
  def seat(_game, nil), do: nil

  def seat(game, player_id) do
    Enum.find_value(game.players, fn {seat, p} -> if p.id == player_id, do: seat end)
  end

  @doc "The current time in the unit of `turn_deadline` and `away` (ms)."
  def now, do: System.system_time(:millisecond)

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
      size: nil,
      ready: MapSet.new(),
      rules: nil,
      starter: 1,
      end_reason: nil,
      rematch: MapSet.new(),
      created_at: DateTime.utc_now(),
      viewers: %{},
      idle_timer: nil,
      turn_timer: nil,
      turn_deadline: nil,
      away: %{}
    }

    {:ok, state |> update_size() |> schedule_idle()}
  end

  @impl true
  def handle_call(:get, _from, state), do: {:reply, {:ok, public(state)}, state}

  def handle_call({:watch, pid, player_id}, _from, state) do
    unless Map.has_key?(state.viewers, pid), do: Process.monitor(pid)
    state = %{cancel_idle(state) | viewers: Map.put(state.viewers, pid, player_id)}
    state = update_away(state)
    broadcast(state)
    {:reply, {:ok, public(state)}, state}
  end

  def handle_call({:join, player, viewport}, _from, %{status: :waiting} = state) do
    allowed = Colours.allowed_against(state.players[1].colour)

    if seat(state, player[:id]),
      do: {:reply, {:error, :already_joined}, state},
      else: do_join(state, player, viewport, allowed)
  end

  def handle_call({:join, _player, _viewport}, _from, state), do: {:reply, {:error, :full}, state}

  def handle_call({:viewport, player_id, viewport}, _from, %{status: status} = state)
      when status in [:waiting, :ready] do
    with {:ok, seat} <- find_seat(state, player_id) do
      state = update_size(%{state | viewports: Map.put(state.viewports, seat, viewport)})
      broadcast(state)
      {:reply, {:ok, public(state)}, state}
    else
      error -> {:reply, error, state}
    end
  end

  def handle_call({:viewport, _player_id, _viewport}, _from, state),
    do: {:reply, {:error, :size_fixed}, state}

  def handle_call({:ready, player_id}, _from, %{status: :ready} = state) do
    with {:ok, seat} <- find_seat(state, player_id) do
      state = %{state | ready: MapSet.put(state.ready, seat)}
      state = if MapSet.size(state.ready) == 2, do: start_round(state, 1), else: state
      broadcast(state)
      {:reply, {:ok, public(state)}, state}
    else
      error -> {:reply, error, state}
    end
  end

  def handle_call({:ready, _player_id}, _from, state), do: {:reply, {:error, :not_ready}, state}

  def handle_call({:place, player_id, coord}, _from, %{status: :playing} = state) do
    with {:ok, seat} <- find_seat(state, player_id),
         {:ok, rules} <- Rules.place(state.rules, seat, coord) do
      state =
        case rules.status do
          :playing -> schedule_turn(%{state | rules: rules})
          {:won, _, _} -> finish(state, rules, :five)
          :draw -> finish(state, rules, :draw)
        end

      broadcast(state)
      {:reply, {:ok, public(state)}, state}
    else
      {:error, reason} -> {:reply, {:error, reason}, state}
    end
  end

  def handle_call({:place, _player_id, _coord}, _from, state),
    do: {:reply, {:error, :not_playing}, state}

  def handle_call({:give_up, player_id}, _from, %{status: :playing} = state) do
    with {:ok, seat} <- find_seat(state, player_id) do
      state = forfeit(state, seat, :gave_up)
      {:reply, {:ok, public(state)}, state}
    else
      error -> {:reply, error, state}
    end
  end

  def handle_call({:give_up, _player_id}, _from, state),
    do: {:reply, {:error, :not_playing}, state}

  def handle_call({:rematch, player_id}, _from, %{status: :finished} = state) do
    with {:ok, seat} <- find_seat(state, player_id) do
      state = %{state | rematch: MapSet.put(state.rematch, seat)}

      state =
        if MapSet.size(state.rematch) == 2,
          do: start_round(state, Rules.other(state.starter)),
          else: state

      broadcast(state)
      {:reply, {:ok, public(state)}, state}
    else
      error -> {:reply, error, state}
    end
  end

  def handle_call({:rematch, _player_id}, _from, state),
    do: {:reply, {:error, :not_finished}, state}

  @impl true
  def handle_info({:DOWN, _ref, :process, pid, _reason}, state) do
    state = %{state | viewers: Map.delete(state.viewers, pid)} |> update_away()
    broadcast(state)
    {:noreply, if(map_size(state.viewers) == 0, do: schedule_idle(state), else: state)}
  end

  def handle_info(:idle, %{viewers: viewers} = state) do
    if map_size(viewers) == 0 do
      {:stop, :normal, state}
    else
      {:noreply, %{state | idle_timer: nil}}
    end
  end

  def handle_info({:turn_timeout, ref}, %{turn_timer: ref, status: :playing} = state),
    do: {:noreply, forfeit(state, state.rules.turn, :timeout)}

  def handle_info({:leave_timeout, seat, deadline}, %{status: :playing} = state) do
    if state.away[seat] == deadline,
      do: {:noreply, forfeit(state, seat, :left)},
      else: {:noreply, state}
  end

  # Stale timers: the turn was played, the player came back or the game is over.
  def handle_info({:turn_timeout, _ref}, state), do: {:noreply, state}
  def handle_info({:leave_timeout, _seat, _deadline}, state), do: {:noreply, state}

  @impl true
  def terminate(_reason, _state), do: broadcast_lobby()

  defp do_join(state, player, viewport, allowed) do
    with {:ok, player} <- validate_player(player, allowed) do
      state =
        %{
          state
          | status: :ready,
            players: Map.put(state.players, 2, player),
            viewports: Map.put(state.viewports, 2, viewport)
        }
        |> update_size()
        |> update_away()

      broadcast(state)
      broadcast_lobby()
      {:reply, {:ok, public(state)}, state}
    else
      error -> {:reply, error, state}
    end
  end

  # A new round on the fixed board size, with `first` starting.
  defp start_round(state, first) do
    {width, height} = state.size

    %{
      state
      | status: :playing,
        rules: Rules.new(width, height, first),
        starter: first,
        end_reason: nil,
        rematch: MapSet.new()
    }
    |> schedule_turn()
    |> update_away()
    |> tap(fn _ -> broadcast_lobby() end)
  end

  defp forfeit(state, seat, reason) do
    {:ok, rules} = Rules.forfeit(state.rules, seat)
    state = finish(state, rules, reason)
    broadcast(state)
    state
  end

  defp finish(state, rules, reason) do
    broadcast_lobby()

    %{cancel_turn(state) | rules: rules, status: :finished, end_reason: reason}
    |> update_away()
  end

  # The board both players can see in full (#022): the smaller width and height.
  defp update_size(state) do
    config = Application.fetch_env!(:agol, :board)

    size =
      state.viewports
      |> Map.values()
      |> Enum.map(&BoardSize.fit(&1, config))
      |> Enum.reduce(fn {w, h}, {mw, mh} -> {min(w, mw), min(h, mh)} end)

    %{state | size: size}
  end

  # Players without a viewer process are away. While playing, each away player
  # gets `:leave_timeout` ms to come back, otherwise they lose (#024).
  defp update_away(%{status: :playing} = state) do
    present = state.viewers |> Map.values() |> MapSet.new()

    away =
      Map.new(state.players, fn {seat, player} ->
        cond do
          MapSet.member?(present, player.id) -> {seat, nil}
          deadline = state.away[seat] -> {seat, deadline}
          true -> {seat, start_leave_timer(seat)}
        end
      end)
      |> Map.reject(fn {_seat, deadline} -> is_nil(deadline) end)

    %{state | away: away}
  end

  defp update_away(state), do: %{state | away: %{}}

  defp start_leave_timer(seat) do
    timeout = config(:leave_timeout)
    deadline = now() + timeout
    Process.send_after(self(), {:leave_timeout, seat, deadline}, timeout)
    deadline
  end

  defp schedule_turn(state) do
    state = cancel_turn(state)
    timeout = config(:turn_timeout)
    ref = make_ref()
    Process.send_after(self(), {:turn_timeout, ref}, timeout)
    %{state | turn_timer: ref, turn_deadline: now() + timeout}
  end

  # The timer message is ignored once the ref no longer matches.
  defp cancel_turn(state), do: %{state | turn_timer: nil, turn_deadline: nil}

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

  defp public(state) do
    state
    |> Map.take([
      :id,
      :status,
      :players,
      :size,
      :rules,
      :end_reason,
      :turn_deadline,
      :away,
      :created_at
    ])
    |> Map.merge(%{
      ready: state.ready |> MapSet.to_list() |> Enum.sort(),
      rematch: state.rematch |> MapSet.to_list() |> Enum.sort(),
      watchers: watchers(state)
    })
  end

  # Spectators (#029): distinct viewers that aren't one of the players.
  defp watchers(state) do
    player_ids = state.players |> Map.values() |> Enum.map(& &1.id)

    state.viewers
    |> Enum.reject(fn {_pid, id} -> id in player_ids end)
    |> Enum.uniq_by(fn {pid, id} -> id || pid end)
    |> length()
  end

  defp schedule_idle(state) do
    state = cancel_idle(state)
    %{state | idle_timer: Process.send_after(self(), :idle, config(:idle_timeout))}
  end

  defp cancel_idle(%{idle_timer: nil} = state), do: state

  defp cancel_idle(state) do
    Process.cancel_timer(state.idle_timer)
    %{state | idle_timer: nil}
  end

  defp config(key), do: Application.fetch_env!(:agol, :five_in_a_row) |> Keyword.fetch!(key)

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
