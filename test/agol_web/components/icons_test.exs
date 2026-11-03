defmodule AgolWeb.IconsTest do
  use ExUnit.Case, async: true

  # Every "tabler-..." icon used in the code must exist in deps/tabler_icons,
  # otherwise the Tailwind plugin silently renders nothing.
  test "all Tabler icon names used in lib/ exist" do
    used =
      for path <- Path.wildcard("lib/**/*.{ex,heex}"),
          [_, name] <- Regex.scan(~r/"tabler-([a-z0-9-]+)"/, File.read!(path)),
          uniq: true,
          do: name

    assert used != []

    missing =
      Enum.reject(used, fn name ->
        {base, dir} =
          if String.ends_with?(name, "-filled"),
            do: {String.replace_suffix(name, "-filled", ""), "filled"},
            else: {name, "outline"}

        File.exists?(Path.join(["deps/tabler_icons/icons", dir, base <> ".svg"]))
      end)

    assert missing == []
  end

  test "no Heroicons are left" do
    for path <- Path.wildcard("lib/**/*.{ex,heex}") do
      refute File.read!(path) =~ ~r/"hero-/, "#{path} still uses a Heroicon"
    end
  end
end
