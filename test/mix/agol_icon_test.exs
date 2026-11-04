defmodule Mix.Tasks.Agol.IconTest do
  # Writes into assets/vendor/tabler-icons, so not async.
  use ExUnit.Case, async: false

  alias Mix.Tasks.Agol.Icon

  @dir "assets/vendor/tabler-icons"

  setup do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  test "downloads an outline or filled icon into the vendor folder" do
    test = self()

    fetch = fn url ->
      send(test, {:fetched, url})
      {:ok, "<svg/>"}
    end

    for {args, file, url_part} <- [
          {["zz-test-icon"], "outline/zz-test-icon.svg", "/icons/outline/zz-test-icon.svg"},
          {["zz-test-icon", "--filled"], "filled/zz-test-icon.svg",
           "/icons/filled/zz-test-icon.svg"}
        ] do
      path = Path.join(@dir, file)
      on_exit(fn -> File.rm(path) end)

      assert Icon.run(args, fetch) == path
      assert File.read!(path) == "<svg/>"
      assert_received {:fetched, url}
      assert url =~ "tabler-icons/v3.50.0" and String.ends_with?(url, url_part)
    end

    assert_received {:mix_shell, :info, ["Use it as class \"tabler-zz-test-icon\"." | _]}
  end

  test "rejects odd names and reports failed downloads" do
    assert_raise Mix.Error, ~r/Not an icon name/, fn ->
      Icon.run(["../x"], fn _ -> {:ok, ""} end)
    end

    assert_raise Mix.Error, ~r/Usage/, fn -> Icon.run([], fn _ -> {:ok, ""} end) end

    assert_raise Mix.Error, ~r/Could not fetch/, fn ->
      Icon.run(["nope"], fn _ -> {:error, {:http, 404}} end)
    end
  end
end
