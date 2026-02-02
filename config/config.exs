# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :calgary_home_search,
  ecto_repos: [CalgaryHomeSearch.Repo],
  generators: [timestamp_type: :utc_datetime, binary_id: true]

config :calgary_home_search, CalgaryHomeSearch.Repo, types: CalgaryHomeSearch.PostGISTypes

# Configure the endpoint
config :calgary_home_search, CalgaryHomeSearchWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: CalgaryHomeSearchWeb.ErrorHTML, json: CalgaryHomeSearchWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: CalgaryHomeSearch.PubSub,
  live_view: [signing_salt: "m9zmQA7T"]

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :calgary_home_search, CalgaryHomeSearch.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  calgary_home_search: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.1.12",
  calgary_home_search: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__)
  ]

# Configure Oban
config :calgary_home_search, Oban,
  repo: CalgaryHomeSearch.Repo,
  queues: [scrapers: 1, geo_sync: 1],
  plugins: [
    {Oban.Plugins.Pruner, max_age: 60 * 60 * 24 * 7},
    {Oban.Plugins.Cron,
     crontab: [
       {"0 */12 * * *", CalgaryHomeSearch.Scrapers.Workers.ScrapeListings},
       {"0 3 * * *", CalgaryHomeSearch.Scrapers.Workers.SyncGeoLayers}
     ]}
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
