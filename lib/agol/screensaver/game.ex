defmodule Agol.Screensaver.Game do
  @moduledoc """
  One running screensaver (backlog #002): a board that advances on its own
  until it stalls (#014).

  The game broadcasts on `topic(id)`:

    * `{:generation, %{generation: n, board: board, live: count, pattern: name}}`
    * `{:stalled, %{generation: n, reason: reason, pattern: name}}` – then the game stops.

  The game also stops when the `:viewer` process exits.
  """
  use GenServer, restart: :temporary

  alias Agol.Life.{Board, RLE, Rule, StallDetector}

  @doc """
  Starts a game under `Agol.Screensaver.Supervisor`.

  Options:

    * `:id` (required) – used for the PubSub topic
    * `:pattern` (required) – an `Agol.Patterns.Pattern` (or a map with `:name`, `:kind`, `:rle`)
    * `:viewer` – a pid; the game stops when it exits
    * `:interval` – ms between generations, or `:manual` to advance with `tick/1` (tests).
      Defaults to config `generations_per_second`.
  """
  def start(opts) do
    DynamicSupervisor.start_child(Agol.Screensaver.Supervisor, {__MODULE__, opts})
  end

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts)

  def topic(id), do: "screensaver:#{id}"

  @doc "Advances one generation. Only for `interval: :manual`."
  def tick(pid), do: GenServer.call(pid, :tick)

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
          board_config[:width],
          board_config[:height],
          config[:random_density]
        ),
      generation: 0,
      detector: StallDetector.new(config[:stall])
    }

    {:ok, state, {:continue, :start}}
  end

  @impl true
  def handle_continue(:start, state), do: state |> publish() |> schedule()

  @impl true
  def handle_info(:tick, state), do: state |> advance() |> publish() |> schedule()

  def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

  @impl true
  def handle_call(:tick, _from, state) do
    case state |> advance() |> publish() do
      {:stop, :normal, state} -> {:stop, :normal, :stalled, state}
      {:ok, state} -> {:reply, :ok, state}
    end
  end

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

    case StallDetector.check(state.detector, state.board) do
      {:ok, detector} ->
        {:ok, %{state | detector: detector}}

      {:stalled, reason, detector} ->
        broadcast(
          state,
          {:stalled, %{generation: state.generation, reason: reason, pattern: state.pattern}}
        )

        {:stop, :normal, %{state | detector: detector}}
    end
  end

  defp schedule({:stop, :normal, state}), do: {:stop, :normal, state}
  defp schedule({:ok, %{interval: :manual} = state}), do: {:noreply, state}

  defp schedule({:ok, state}) do
    Process.send_after(self(), :tick, state.interval)
    {:noreply, state}
  end

  defp broadcast(state, message),
    do: Phoenix.PubSub.broadcast(Agol.PubSub, topic(state.id), message)
end
