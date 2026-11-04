defmodule AgolWeb.IconsTest do
  use ExUnit.Case, async: true

  # Every "tabler-..." icon used in the code must be vendored in
  # assets/vendor/tabler-icons, otherwise the Tailwind plugin silently renders
  # nothing. Add a missing one with `mix agol.icon NAME`.
  test "all Tabler icon names used in lib/ exist" do
    # (the Mix tasks' help texts only show example names)
    used =
      for path <- Path.wildcard("lib/**/*.{ex,heex}"),
          not String.starts_with?(path, "lib/mix/"),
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

        File.exists?(Path.join(["assets/vendor/tabler-icons", dir, base <> ".svg"]))
      end)

    assert missing == [], "not vendored: #{Enum.join(missing, ", ")} – run mix agol.icon NAME"
  end

  test "no Heroicons are left" do
    for path <- Path.wildcard("lib/**/*.{ex,heex}") do
      refute File.read!(path) =~ ~r/"hero-/, "#{path} still uses a Heroicon"
    end
  end
end
