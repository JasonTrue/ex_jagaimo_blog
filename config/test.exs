import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :ex_jagaimo_blog, ExJagaimoBlog.Repo,
  username: "postgres",
  password: "postgres",
  database: "exjagaimoblog_test#{System.get_env("MIX_TEST_PARTITION")}",
  hostname: "localhost",
  pool: Ecto.Adapters.SQL.Sandbox

# server: true so PhoenixTest.Playwright's real browser (a separate OS
# process) has something listening on port 4002 to drive.
config :ex_jagaimo_blog, ExJagaimoBlogWeb.Endpoint,
  http: [port: 4002],
  server: true,
  domain_opts: [
    host_suffix: ".localtest.me",
    optional_suffixes: [".localtest.me"]
  ]

# See the Phoenix.Ecto.SQL.Sandbox plug in endpoint.ex.
config :ex_jagaimo_blog, :sql_sandbox, true

config :phoenix_test, otp_app: :ex_jagaimo_blog, endpoint: ExJagaimoBlogWeb.Endpoint

# timeout is higher than the library default (2s) because on a shared CI
# runner, the headless browser's websocket connect races the rest of
# mix test's async load for CPU -- see phoenix_test_playwright's README,
# "Common problems" > "Test failure in CI (timeout)".
config :phoenix_test,
  playwright: [
    browser_pool: :chromium_pool,
    browser_pools: [[id: :chromium_pool, browser: :chromium]],
    js_logger: nil,
    timeout: :timer.seconds(10)
  ]

# Print only warnings and errors during test
config :logger, level: :warning

# Only in tests, remove the complexity from the password hashing algorithms
config :bcrypt_elixir, :log_rounds, 1
config :argon2_elixir, t_cost: 1, m_cost: 8

config :ex_jagaimo_blog, ExJagaimoBlog.Mailer, adapter: Swoosh.Adapters.Test

config :ex_jagaimo_blog,
  images_upload_role_arn: "arn:aws:iam::123456789012:role/jagaimoblog-image-uploads-test"

# Tests shouldn't make real network calls to a search index.
config :ex_jagaimo_blog, ExJagaimoBlog.Search, enabled: false
