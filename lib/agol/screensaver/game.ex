defmodule Agol.Screensaver.Game do
  @moduledoc """
  One running screensaver (backlog #002): a board that advances on its own
  until it stalls (#014).

  The game broadcasts on `topic(id)`:

    * `{:generation, %{generation: n, board: board, live: count, pattern: name}}`
    * `{:stalled, %{generation: n, reason: reason, pattern: name}}` – then the game pauses.

  A paused game resumes with `continue/1` ("continue anyway"); stall detection
  is then off for the rest of the run. The game stops with `stop/1` or when the
  `:viewer` process exits.
  """
  use GenServer, restart: :temporary

  alias Agol.Life.{Board, RLE, Rule, StallDetector}

  @doc """
  Starts a game under `Agol.Screensaver.Supervisor`.

  Options:

    * `:id` (required) – used for the PubSub topic
    * `:pattern` (required) – an `Agol.Patterns.Pattern` (or a map with `:name`, `:kind`, `:rle`)
    * `:viewer` – a pid; the game stops when it exits
    * `:width`, `:height` – board size in cells. Defaults to the `:board` config.
    * `:interval` – ms between generations, or `:manual` to advance with `tick/1` (tests).
      Defaults to config `generations_per_second`.
  """
  def start(opts) do
    DynamicSupervisor.start_child(Agol.Screensaver.Supervisor, {__MODULE__, opts})
  end

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts)

  def topic(id), do: "screensaver:#{id}"

  @doc "Advances one generation. Only for `interval: :manual`. Returns `:stalled` when paused."
  def tick(pid), do: GenServer.call(pid, :tick)

  @doc "Resumes a paused (stalled) game with stall detection turned off."
  def continue(pid), do: GenServer.call(pid, :continue)

  @doc "Stops the game. Does nothing if it has already stopped."
  def stop(pid) do
    GenServer.stop(pid, :normal)
  catch
    :exit, _ -> :ok
  end

  @impl true
  def init(opts) do
    config = Application.fetch_env!(:agol, :screensaver)
    board_config = Application.fetch_env!(:agol, :board)
    pattern = Keyword.fetch!(opts, :pattern)

    if viewer = opts[:viewer], do: Process.monitor(viewer)

    state = %{
      id: Keyword.fetch!(opts, :id),
      pattern: pattern.name,
      rule: Rule.parse!(config[:rule]),
      interval: Keyword.get(opts, :interval, div(1000, config[:generations_per_second])),
      board:
        initial_board(
          pattern,
          Keyword.get(opts, :width, board_config[:width]),
          Keyword.get(opts, :height, board_config[:height]),
          config[:random_density]
        ),
      generation: 0,
      status: :running,
      detector: StallDetector.new(config[:stall])
    }

    {:ok, state, {:continue, :start}}
  end

  @impl true
  def handle_continue(:start, state), do: state |> publish() |> schedule()

  @impl true
  def handle_info(:tick, %{status: :running} = state),
    do: state |> advance() |> publish() |> schedule()

  def handle_info(:tick, state), do: {:noreply, state}

  def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

  @impl true
  def handle_call(:tick, _from, %{status: :stalled} = state), do: {:reply, :stalled, state}

  def handle_call(:tick, _from, state) do
    case state |> advance() |> publish() do
      {:stalled, state} -> {:reply, :stalled, state}
      {:ok, state} -> {:reply, :ok, state}
    end
  end

  def handle_call(:continue, _from, %{status: :stalled} = state) do
    {:noreply, state} = schedule({:ok, %{state | status: :running, detector: nil}})
    {:reply, :ok, state}
  end

  def handle_call(:continue, _from, state), do: {:reply, {:error, :not_stalled}, state}

  defp initial_board(%{kind: :random}, width, height, density),
    do: Board.random(width, height, density)

  defp initial_board(%{kind: :rle, rle: text}, width, height, _density) do
    rle = RLE.parse!(text)
    Board.centered(width, height, rle.cells, rle.width, rle.height)
  end

  defp advance(state),
    do: %{state | board: Board.step(state.board, state.rule), generation: state.generation + 1}

  # Checks for a stall, then broadcasts the generation (and the stall, if any).
  defp publish(state) do
    broadcast(
      state,
      {:generation,
       %{
         generation: state.generation,
         board: state.board,
         live: Board.live_count(state.board),
         pattern: state.pattern
       }}
    )

    case check(state) do
      {:ok, detector} ->
        {:ok, %{state | detector: detector}}

      {:stalled, reason, detector} ->
        broadcast(
          state,
          {:stalled, %{generation: state.generation, reason: reason, pattern: state.pattern}}
        )

        {:stalled, %{state | status: :stalled, detector: detector}}
    end
  end

  # After "continue anyway" the detector is nil: no more stall checks.
  defp check(%{detector: nil}), do: {:ok, nil}
  defp check(state), do: StallDetector.check(state.detector, state.board)

  defp schedule({:stalled, state}), do: {:noreply, state}
  defp schedule({:ok, %{interval: :manual} = state}), do: {:noreply, state}

  defp schedule({:ok, state}) do
    Process.send_after(self(), :tick, state.interval)
    {:noreply, state}
  end

  defp broadcast(state, message),
    do: Phoenix.PubSub.broadcast(Agol.PubSub, topic(state.id), message)
end
