import Config

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  config :ex_jagaimo_blog,
         ExJagaimoBlog.Repo,
         # ssl: true,
         url: database_url,
         pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10")

  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  config :ex_jagaimo_blog,
         ExJagaimoBlogWeb.Endpoint,
         http: [
           port: String.to_integer(System.get_env("PORT") || "4000"),
           transport_options: [
             socket_opts: [:inet6]
           ]
         ],
         secret_key_base: secret_key_base,
         server: true

  smtp_relay =
    System.get_env("SMTP_RELAY") ||
      raise """
      environment variable SMTP_RELAY is missing.
      This is required so account confirmation, password reset, and magic
      link login emails can actually be delivered. For example: smtp.example.com
      """

  starttls = System.get_env("STARTTLS", "false") == "true"

  config :ex_jagaimo_blog, ExJagaimoBlog.Mailer,
    adapter: Swoosh.Adapters.SMTP,
    relay: smtp_relay,
    username: System.get_env("SMTP_USERNAME"),
    password: System.get_env("SMTP_PASSWORD"),
    port: String.to_integer(System.get_env("SMTP_PORT") || "587"),
    tls: if(starttls, do: :always, else: :never),
    auth: :always
end

meili_url = System.get_env("MEILI_URL", "http://localhost:7700")
meili_master_key = System.get_env("MEILI_MASTER_KEY")

config :ex_jagaimo_blog,
       ExJagaimoBlog.Search,
       url: meili_url,
       api_key: meili_master_key
