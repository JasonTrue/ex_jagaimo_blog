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

  socket "/socket", ExJagaimoBlogWeb.UserSocket,
    websocket: true,
    longpoll: false

  # check_origin isn't set here -- leaving it out falls back to this
  # endpoint's own :check_origin config, which differs per environment (dev
  # disables it entirely for localhost convenience; prod points it at
  # BlogHelper.valid_origin?/1 -- see config/prod.exs). Setting it directly
  # in this socket's options would apply to every environment unconditionally,
  # which is what broke a plain `mix phx.server` + localhost:4000 in dev
  # the first time this was tried.
  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]]

  # Serve at "/" the static files from "priv/static" directory.
  #
  # You should set gzip to true if you are running phx.digest
  # when deploying your static files in production.
  plug Plug.Static,
    at: "/",
    from: :ex_jagaimo_blog,
    gzip: false,
    only: ~w(css fonts images js favicon.ico robots.txt)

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
  plug ExJagaimoBlogWeb.Router
end
