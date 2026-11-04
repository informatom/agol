defmodule AgolWeb.FiveComponents do
  @moduledoc "Shared pieces of the Five in a row pages."
  use Phoenix.Component

  import AgolWeb.CoreComponents, only: [icon: 1]

  alias AgolWeb.Layouts

  @doc "A colour swatch for a colour name (CSS variable `--colour-<name>`)."
  attr :colour, :string, required: true
  attr :class, :string, default: nil

  def swatch(assigns) do
    ~H"""
    <span class={["agol-swatch align-middle", @class]} style={"--swatch: var(--colour-#{@colour})"} />
    """
  end

  @doc "Radio chips to pick one of `colours`."
  attr :colours, :list, required: true
  attr :selected, :string, default: nil
  attr :id, :string, default: "colour-picker"

  def colour_picker(assigns) do
    ~H"""
    <div id={@id} role="radiogroup" aria-label="Your colour" class="grid grid-cols-5 gap-1">
      <label
        :for={colour <- @colours}
        id={"#{@id}-#{colour}"}
        class="agol-chip flex flex-col items-center gap-1 cursor-pointer rounded-field border border-base-300 px-1 py-2 text-xs hover:border-primary has-checked:border-primary has-checked:bg-base-200 has-focus-visible:outline-2 has-focus-visible:outline-primary"
      >
        <input
          type="radio"
          name="colour"
          value={colour}
          checked={@selected == colour}
          class="sr-only"
        />
        <.swatch colour={colour} class="size-5" />
        {colour}
      </label>
    </div>
    """
  end

  @doc """
  Spectators (#029): one person icon per watcher, up to 10, then "+n".
  Nothing when nobody watches.
  """
  attr :count, :integer, required: true
  attr :class, :any, default: nil

  @max_icons 10

  def watchers(assigns) do
    assigns =
      assign(assigns,
        icons: min(assigns.count, @max_icons),
        more: max(assigns.count - @max_icons, 0)
      )

    ~H"""
    <div
      :if={@count > 0}
      id="watchers"
      class={["flex items-center gap-0.5 text-sm", @class]}
      title={watching_text(@count)}
      aria-label={watching_text(@count)}
    >
      <.icon :for={_ <- 1..@icons//1} name="tabler-user" class="size-4" />
      <span :if={@more > 0} id="watchers-more" class="ml-1 tabular-nums">+{@more}</span>
    </div>
    """
  end

  defp watching_text(1), do: "1 person watching"
  defp watching_text(count), do: "#{count} people watching"

  @doc "The nickname remembered in this browser (connect param `nickname`), cleaned up."
  def remembered_name(params) do
    case params do
      %{"nickname" => name} when is_binary(name) -> name |> String.trim() |> String.slice(0, 20)
      _ -> ""
    end
  end

  @doc "The top-right corner: back to the screensaver and the theme switcher."
  def corner(assigns) do
    ~H"""
    <div class="absolute top-2 right-2 flex items-center gap-2 z-10">
      <.link
        navigate="/"
        id="to-screensaver"
        class="agol-glow flex p-2 rounded-full border border-base-300 bg-base-200 hover:border-primary"
        title="Screensaver"
        aria-label="Screensaver"
      >
        <.icon name="tabler-player-play" class="size-4" />
      </.link>
      <div class="w-28"><Layouts.theme_toggle /></div>
    </div>
    """
  end
end
