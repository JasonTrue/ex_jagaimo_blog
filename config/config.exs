# This file is responsible for configuring your application
# and its dependencies with the aid of the Mix.Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :ex_jagaimo_blog,
  ecto_repos: [ExJagaimoBlog.Repo]

config :ex_jagaimo_blog, ExJagaimoBlog.Repo,
  migration_timestamps: [type: :utc_datetime],
  migration_source: "phx_schema_migrations"

config :ex_jagaimo_blog, Oban,
  engine: Oban.Engines.Basic,
  repo: ExJagaimoBlog.Repo,
  queues: [publishing: 1, images: 5, image_sizes: 1, summaries: 2, related_posts: 1],
  plugins: [
    {Oban.Plugins.Cron,
     crontab: [
       {"@daily", ExJagaimoBlog.Blogs.PostHistoryWorker},
       {"@daily", ExJagaimoBlog.RelatedPosts.RefreshWorker}
     ]}
  ]

# The AddObanMet migration creates the function Oban Web's job counts use.
config :oban_met, reporter: [auto_migrate: false]

# We only use Swoosh's Local/Test/SMTP adapters, none of which call out to
# an email-provider HTTP API, so the api_client (which would need Hackney
# or Finch as an HTTP client) can be disabled entirely.
config :swoosh, :api_client, false

config :ex_jagaimo_blog, :scopes,
  user: [
    default: true,
    module: ExJagaimoBlog.Accounts.Scope,
    assign_key: :current_scope,
    access_path: [:user, :id],
    schema_key: :user_id,
    schema_type: :id,
    schema_table: :users,
    test_data_fixture: ExJagaimoBlog.AccountsFixtures,
    test_setup_helper: :register_and_log_in_user
  ]

config :ex_jagaimo_blog, ExJagaimoBlog.Summaries,
  model: "claude-sonnet-5-6",
  aws_region: "us-west-2"

# Configures the endpoint
config :ex_jagaimo_blog, ExJagaimoBlogWeb.Endpoint,
  url: [host: "localhost"],
  secret_key_base: "E3JB+ASCj288cNlnBdtSRYOE1CrQX9L8dY4db81AG/dtAXA/SrwH/wJkuEndUkcO",
  render_errors: [view: ExJagaimoBlogWeb.ErrorHTML, accepts: ~w(html json), layout: false],
  pubsub_server: ExJagaimoBlog.PubSub,
  live_view: [signing_salt: "2ZIQenh4"]

# Dev/test-only key (overridden in prod via config/runtime.exs's required
# SECRETS_ENCRYPTION_KEY env var). Generated with
# :crypto.strong_rand_bytes(32) |> Base.encode64() -- not meant to protect
# anything in dev/test, just to keep ExJagaimoBlog.Crypto usable without
# extra setup in those envs.
config :ex_jagaimo_blog, ExJagaimoBlog.Crypto, key: "zLEMrMXWtMR9s7RNWhWm3praghxgOtwB+aFBIiKq6hU="

# Configures Elixir's Logger
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.28.2",
  default: [
    args: ~w(js/app.js --bundle --target=es2017 --outfile=../priv/static/js/app.js),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ],
  post_editor: [
    args:
      ~w(js/post_editor.js --bundle --target=es2017 --outfile=../priv/static/js/post_editor.js),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ],
  cookie_consent: [
    args:
      ~w(js/cookie_consent.js --bundle --target=es2017 --outfile=../priv/static/js/cookie_consent.js),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ],
  blog_editor: [
    args:
      ~w(js/blog_editor.js --bundle --target=es2017 --outfile=../priv/static/js/blog_editor.js),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.5",
  default: [
    args: ~w(
      --input=css/app.css
      --output=../priv/static/css/app.css
    ),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{Mix.env()}.exs"
