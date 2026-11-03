defmodule Mix.Tasks.Test.Browser do
  @shortdoc "Runs the browser smoke tests (headless Chrome) against a fresh server"

  @moduledoc """
  Builds the assets, starts agol on its own port (default 4123, so a running
  `mix phx.server` on 4000 is not disturbed) and runs `test/browser/run.mjs`
  in headless Chrome: the screensaver in both themes, and two tabs playing
  Five in a row. Screenshots end up in `tmp/browser/`.

      mix test.browser
      mix test.browser --port 4200

  Needs `node` (18+) and Chrome (`google-chrome`, or set `$CHROME`).
  Uses the dev database (seeded pattern library). See backlog #028.
  """
  use Mix.Task

  @impl true
  def run(args) do
    {opts, _} = OptionParser.parse!(args, strict: [port: :integer])
    port = opts[:port] || 4123
    node = System.find_executable("node") || Mix.raise("node not found")

    Mix.Task.run("assets.build")
    # Load runtime config first, then override the endpoint for this run.
    Mix.Task.run("app.config")

    endpoint = Application.get_env(:agol, AgolWeb.Endpoint, [])

    Application.put_env(
      :agol,
      AgolWeb.Endpoint,
      Keyword.merge(endpoint,
        server: true,
        http: [ip: {127, 0, 0, 1}, port: port],
        watchers: [],
        code_reloader: false
      )
    )

    Mix.Task.run("app.start")
    Logger.configure(level: :warning)

    base = "http://localhost:#{port}"
    Mix.shell().info("Browser tests against #{base}")

    {_, status} =
      System.cmd(node, ["test/browser/run.mjs", base, "tmp/browser"],
        into: IO.stream(:stdio, :line),
        stderr_to_stdout: true
      )

    if status != 0, do: exit({:shutdown, status})
  end
end
