import Config

config :ash,
  policies: [show_policy_breakdowns?: true],
  keyset_signing_secret: "8uVLtIlcJsQ/OA/RSUAuqV+Z3Ms9YkRQlQgQv/NnTvo",
  disable_async?: true

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :agol, Agol.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "agol_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :agol, AgolWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "vKQDFN+mmDueo1qMriIkn7SZpQui6nVt7iwqAvNACyxfwXWKV0pbmh+NkB6/TsPI",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Advance screensaver games by hand in tests (Agol.Screensaver.Game.tick/1)
config :agol, :screensaver_game, interval: :manual

# Tests seed their own one-pattern library and expect it to run first.
config :agol, :screensaver, first_pattern: ""

# Five in a row: short idle timeout so tests can see games end
# Tests that need short turn or leave timeouts set them with Application.put_env.
config :agol, :five_in_a_row, idle_timeout: 50, turn_timeout: 100_000, leave_timeout: 100_000
