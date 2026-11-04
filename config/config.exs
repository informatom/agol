# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

# These enable behaviors that will become the default in the next major
# version of Ash. Setting them now opts your application into the new
# behavior and ensures a seamless upgrade. See the backwards compatibility
# guide for an explanation of each setting:
# https://hexdocs.pm/ash/backwards-compatibility-config.html
config :ash,
  allow_forbidden_field_for_relationships_by_default: true,
  include_embedded_source_by_default?: false,
  show_keysets_for_all_actions?: false,
  default_page_type: :keyset,
  policies: [no_filter_static_forbidden_reads?: false],
  keep_read_action_loads_when_loading?: false,
  default_actions_require_atomic?: true,
  read_action_after_action_hooks_in_order?: true,
  bulk_actions_default_to_errors?: true,
  transaction_rollback_on_error?: true,
  redact_sensitive_values_in_errors?: true,
  default_string_length_count: :codepoints,
  infer_generic_action_reactors?: false,
  many_to_many_destroy_destination_on_match?: true,
  known_types: [AshPostgres.Timestamptz, AshPostgres.TimestamptzUsec]

config :spark,
  formatter: [
    remove_parens?: true,
    "Ash.Resource": [
      section_order: [
        :postgres,
        :resource,
        :code_interface,
        :actions,
        :policies,
        :pub_sub,
        :preparations,
        :changes,
        :validations,
        :multitenancy,
        :attributes,
        :relationships,
        :calculations,
        :aggregates,
        :identities
      ]
    ],
    "Ash.Domain": [section_order: [:resources, :policies, :authorization, :domain, :execution]]
  ]

config :agol,
  ecto_repos: [Agol.Repo],
  ash_domains: [Agol.Patterns],
  generators: [timestamp_type: :utc_datetime]

# Board (backlog #001): 20 x 20 px cells. The screensaver fills the viewer's
# window (Agol.Life.BoardSize), clamped to min/max. width x height is the
# fallback when the window size is unknown. The minimum is small enough for
# phones (a Fairphone 6 is ~412 px wide = 20 cells).
config :agol, :board,
  cell_size: 20,
  width: 95,
  height: 45,
  min_width: 10,
  min_height: 10,
  max_width: 400,
  max_height: 250

# Five in a row (backlog #020-#033), all in ms:
# - idle_timeout: the game ends when nobody has watched it this long.
# - turn_timeout: time per turn; running out loses the game (#033).
# - leave_timeout: a player who closed their tab while playing has this long to
#   come back, otherwise they lose (#024).
config :agol, :five_in_a_row,
  idle_timeout: 60_000,
  turn_timeout: 100_000,
  leave_timeout: 100_000

# Screensaver tuning values (backlog #017)
config :agol, :screensaver,
  # The first game of every visit (#034): a pattern name ("Random" = random
  # cells, Agol.Patterns.Seeder.random_name/0); "" = random pick from the library.
  first_pattern: "Random",
  rule: "B3/S23",
  generations_per_second: 5,
  random_density: 0.25,
  stall: [history_size: 30, flat_window: 200, flat_tolerance: 0.03]

# Configure the endpoint
config :agol, AgolWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: AgolWeb.ErrorHTML, json: AgolWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Agol.PubSub,
  live_view: [signing_salt: "mXfiv69e"]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  agol: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ],
  # Service worker (PWA): must be served from the root, at /sw.js
  sw: [
    args: ~w(js/sw.ts --bundle --target=es2022 --format=iife --outfile=../priv/static/sw.js),
    cd: Path.expand("../assets", __DIR__)
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.3",
  agol: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
