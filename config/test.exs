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
# process) has something listening on port 4002 to drive. check_origin is
# a static allowlist, not prod's DB-backed MFA (BlogHelper.valid_origin?/1)
# -- that MFA runs a query, and a websocket upgrade's check_origin call
# happens outside the normal Plug pipeline, before Phoenix.Ecto.SQL.Sandbox
# has a chance to allow the connecting process access to this test's
# sandboxed DB connection, so it would raise a DBConnection.OwnershipError
# for every socket connection, same-origin ones included. "localhost:4002"
# covers ordinary feature tests; the post-embed-test.example.com entry
# covers ExJagaimoBlogWeb.Features.ImageUploadTest's one test that visits a
# blog by its own (not localhost) host, needed for /posts/new to resolve a
# blog at all -- see that test for why.
config :ex_jagaimo_blog, ExJagaimoBlogWeb.Endpoint,
  http: [port: 4002],
  server: true,
  check_origin: ["//localhost:4002", "//post-embed-test.example.com.localtest.me:4002"],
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

# Tests shouldn't ping the real public WebSub hub.
config :ex_jagaimo_blog, ExJagaimoBlog.WebSub, enabled: false

# Fake credentials: tests inject a fake responder and never call either provider.
config :ex_jagaimo_blog, ExJagaimoBlog.Summaries,
  api_key: "test-anthropic-key",
  aws_workspace_id: "wrkspc_test"

config :ex_aws,
  access_key_id: "AKIATEST",
  secret_access_key: "test-secret"

# testing: :manual -- jobs are enqueued as normal DB rows but never picked
# up by a running queue, so a test asserts on what got enqueued (via
# Oban.Testing) and/or drains it explicitly, instead of racing a real
# background processor.
config :ex_jagaimo_blog, Oban, testing: :manual

# The Oban dashboard won't load without these metrics, which are off in tests by default.
config :oban_met, auto_testing_modes: [:disabled, :manual]
