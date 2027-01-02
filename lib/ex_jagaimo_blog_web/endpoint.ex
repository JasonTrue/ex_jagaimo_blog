defmodule ExJagaimoBlogWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :ex_jagaimo_blog

  # The session will be stored in the cookie and signed,
  # this means its contents can be read but not tampered with.
  # Set :encryption_salt if you would also like to encrypt it.
  @session_options [
    store: :cookie,
    key: "_exjagaimoblog_key",
    signing_salt: "fHLMzLCu"
  ]

  # Exposed so PhoenixTest.Playwright.add_session_cookie/3 can sign a
  # session cookie for a real browser the same way plug Plug.Session below
  # does for a normal request.
  def session_options, do: @session_options

  socket "/socket", ExJagaimoBlogWeb.UserSocket,
    websocket: true,
    longpoll: false

  # check_origin isn't set here -- leaving it out falls back to this
  # endpoint's own :check_origin config, which differs per environment (dev
  # disables it entirely for localhost convenience; prod points it at
  # BlogHelper.valid_origin?/1 -- see config/prod.exs).
  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [:user_agent, session: @session_options]]

  # Lets a real browser driven by PhoenixTest.Playwright (a separate OS
  # process from the test) share the test's own Ecto sandbox transaction,
  # via a User-Agent header the test case sets. Only compiled in when
  # config :ex_jagaimo_blog, :sql_sandbox is true (test env only).
  if Application.compile_env(:ex_jagaimo_blog, :sql_sandbox) do
    plug Phoenix.Ecto.SQL.Sandbox,
      at: "/sandbox",
      repo: ExJagaimoBlog.Repo,
      timeout: 15_000
  end

  # Files requested without a version in their address. In development that
  # includes the stylesheet and scripts, so browsers must keep checking them.
  @unversioned_cache_control if code_reloading?, do: "public", else: "public, max-age=86400"

  # Serve at "/" the static files from "priv/static" directory.
  #
  # You should set gzip to true if you are running phx.digest
  # when deploying your static files in production.
  plug Plug.Static,
    at: "/",
    from: :ex_jagaimo_blog,
    gzip: false,
    cache_control_for_etags: @unversioned_cache_control,
    only: ~w(css fonts images js favicon.ico)

  # Code reloading can be explicitly enabled under the
  # :code_reloader configuration of your endpoint.
  if code_reloading? do
    socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
    plug Phoenix.LiveReloader
    plug Phoenix.CodeReloader
    plug Phoenix.Ecto.CheckRepoStatus, otp_app: :ex_jagaimo_blog
  end

  plug Phoenix.LiveDashboard.RequestLogger,
    param_key: "request_logger",
    cookie_key: "request_logger"

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug ExJagaimoBlogWeb.Plugs.LegacyAspxRedirect
  plug ExJagaimoBlogWeb.Router
end
