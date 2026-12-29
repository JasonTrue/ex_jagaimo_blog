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

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :ex_jagaimo_blog, ExJagaimoBlogWeb.Endpoint,
  http: [port: 4002],
  server: false,
  domain_opts: [
    host_suffix: ".localtest.me",
    optional_suffixes: [".localtest.me"]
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
