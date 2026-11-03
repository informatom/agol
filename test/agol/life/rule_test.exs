defmodule Agol.Life.RuleTest do
  use ExUnit.Case, async: true

  alias Agol.Life.Rule

  test "parses Conway's rule into bit masks" do
    assert {:ok, %Rule{notation: "B3/S23", birth: 0b1000, survive: 0b1100}} = Rule.parse("B3/S23")
    assert Rule.conway() == Rule.parse!("B3/S23")
  end

  test "parses other Life-like rules" do
    assert {:ok, %Rule{birth: 0b1001000, survive: 0b1100}} = Rule.parse("B36/S23")
    assert {:ok, %Rule{birth: 0b100, survive: 0}} = Rule.parse("B2/S")
  end

  test "is case-insensitive and normalises the notation" do
    assert {:ok, %Rule{notation: "B3/S23"}} = Rule.parse(" b3/s23 ")
  end

  test "rejects invalid rules" do
    assert {:error, :invalid_rule} = Rule.parse("B9/S23")
    assert {:error, :invalid_rule} = Rule.parse("23/3")
    assert_raise ArgumentError, fn -> Rule.parse!("nope") end
  end
end
