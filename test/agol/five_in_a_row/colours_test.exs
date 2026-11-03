defmodule Agol.FiveInARow.ColoursTest do
  use ExUnit.Case, async: true

  alias Agol.FiveInARow.Colours

  doctest Colours

  test "there are 10 colours" do
    assert length(Colours.all()) == 10
    assert Colours.valid?("red")
    refute Colours.valid?("beige")
  end

  test "player 2 can't pick the same colour or its wheel neighbours" do
    allowed = Colours.allowed_against("blue")
    assert length(allowed) == 7
    refute "blue" in allowed
    refute "cyan" in allowed
    refute "violet" in allowed
  end

  test "the wheel wraps around" do
    refute "magenta" in Colours.allowed_against("red")
    refute "orange" in Colours.allowed_against("red")
    refute "red" in Colours.allowed_against("magenta")
  end

  test "every colour has a CSS variable in both themes" do
    css = File.read!("assets/css/app.css")

    for theme <- ["matrix", "paper"], colour <- Colours.all() do
      [block] = Regex.run(~r/\[data-theme=#{theme}\] \{[^}]*\}/s, css)
      assert block =~ "--colour-#{colour}:", "#{theme} lacks --colour-#{colour}"
    end
  end
end
