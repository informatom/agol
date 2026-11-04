defmodule Mix.Tasks.Agol.Icon do
  @shortdoc "Vendors a Tabler icon into assets/vendor/tabler-icons"

  @moduledoc """
  Downloads one Tabler icon (https://tabler.io/icons) into
  `assets/vendor/tabler-icons/`, so it can be used as a `tabler-NAME` class.
  Only the icons in use are vendored: the whole Tabler repository is over 1 GB.

      mix agol.icon trophy            # outline: class "tabler-trophy"
      mix agol.icon heart --filled    # filled:  class "tabler-heart-filled"
      mix agol.icon --license         # Tabler's LICENSE (MIT)

  Fetches from the `#{"v3.50.0"}` tag on GitHub; the next asset build picks it up.
  """
  use Mix.Task

  @version "v3.50.0"
  @base "https://raw.githubusercontent.com/tabler/tabler-icons/#{@version}"
  @dir "assets/vendor/tabler-icons"

  @impl true
  def run(args, fetch \\ &fetch/1) do
    case OptionParser.parse(args, strict: [filled: :boolean, license: :boolean]) do
      {[license: true], [], []} ->
        write(fetch, "#{@base}/LICENSE", Path.join(@dir, "LICENSE"))

      {opts, [name], []} ->
        unless name =~ ~r/\A[a-z0-9-]+\z/, do: Mix.raise("Not an icon name: #{inspect(name)}")
        style = if opts[:filled], do: "filled", else: "outline"

        path = write(fetch, url(name, style), Path.join([@dir, style, "#{name}.svg"]))
        class = if opts[:filled], do: "tabler-#{name}-filled", else: "tabler-#{name}"
        Mix.shell().info("Use it as class \"#{class}\".")
        path

      _ ->
        Mix.raise("Usage: mix agol.icon NAME [--filled] | mix agol.icon --license")
    end
  end

  @doc false
  def url(name, style), do: "#{@base}/icons/#{style}/#{name}.svg"

  defp write(fetch, url, path) do
    case fetch.(url) do
      {:ok, body} ->
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, body)
        Mix.shell().info("Wrote #{path}")
        path

      {:error, reason} ->
        Mix.raise("Could not fetch #{url}: #{inspect(reason)}")
    end
  end

  defp fetch(url) do
    {:ok, _} = Application.ensure_all_started([:inets, :ssl])

    request = {String.to_charlist(url), []}

    ssl = [
      verify: :verify_peer,
      cacerts: :public_key.cacerts_get(),
      # accept wildcard certificates (*.githubusercontent.com)
      customize_hostname_check: [match_fun: :public_key.pkix_verify_hostname_match_fun(:https)]
    ]

    case :httpc.request(:get, request, [ssl: ssl], body_format: :binary) do
      {:ok, {{_, 200, _}, _headers, body}} -> {:ok, body}
      {:ok, {{_, status, _}, _headers, _body}} -> {:error, {:http, status}}
      {:error, reason} -> {:error, reason}
    end
  end
end
