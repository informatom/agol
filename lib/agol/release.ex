defmodule Agol.Release do
  @moduledoc """
  Tasks for the release, where Mix is not available (DOCKER.md):

      bin/agol eval "Agol.Release.setup()"

  The Docker entrypoint runs `setup/0` before every start.
  """

  @app :agol

  @doc "Runs all pending migrations, then imports the pattern library (idempotent)."
  def setup do
    migrate()
    seed()
  end

  @doc "Runs all pending migrations."
  def migrate do
    load_app()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end

  @doc "Imports `priv/patterns/*.rle` into the pattern library (#015); updates existing ones."
  def seed do
    load_app()

    for repo <- repos() do
      {:ok, _, _} =
        Ecto.Migrator.with_repo(repo, fn _repo ->
          patterns = Agol.Patterns.Seeder.run()
          IO.puts("Pattern library: #{length(patterns)} patterns.")
        end)
    end
  end

  defp repos, do: Application.fetch_env!(@app, :ecto_repos)

  defp load_app, do: Application.load(@app)
end
