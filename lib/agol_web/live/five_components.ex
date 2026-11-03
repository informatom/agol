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
