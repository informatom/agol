defmodule Agol.Life.BoardSizeTest do
  use ExUnit.Case, async: true

  alias Agol.Life.BoardSize

  doctest BoardSize

  @config [
    cell_size: 20,
    width: 95,
    height: 45,
    min_width: 10,
    min_height: 10,
    max_width: 400,
    max_height: 250
  ]

  test "fits as many 20 px cells as the window allows" do
    assert BoardSize.fit(%{"width" => 1920, "height" => 1080}, @config) == {96, 54}
    assert BoardSize.fit(%{"width" => 1919, "height" => 1079}, @config) == {95, 53}
  end

  test "accepts sizes as strings, as LiveView connect params send them" do
    assert BoardSize.fit(%{"width" => "1920", "height" => "913"}, @config) == {96, 45}
    assert BoardSize.fit(%{"width" => "1000.5", "height" => "610"}, @config) == {50, 30}
  end

  test "ignores strings that are not numbers" do
    assert BoardSize.fit(%{"width" => "1920px", "height" => "913"}, @config) == {95, 45}
  end

  test "accepts fractional pixel sizes" do
    assert BoardSize.fit(%{"width" => 1000.5, "height" => 610.9}, @config) == {50, 30}
  end

  test "fits a phone without going wider than the screen" do
    # Fairphone 6 in portrait, CSS pixels
    assert BoardSize.fit(%{"width" => 412, "height" => 915}, @config) == {20, 45}
  end

  test "clamps tiny and huge windows" do
    assert BoardSize.fit(%{"width" => 100, "height" => 100}, @config) == {10, 10}
    assert BoardSize.fit(%{"width" => 100_000, "height" => 100_000}, @config) == {400, 250}
  end

  test "falls back to the configured size without a usable window size" do
    assert BoardSize.fit(nil, @config) == {95, 45}
    assert BoardSize.fit(%{"width" => "wide"}, @config) == {95, 45}
  end
end
