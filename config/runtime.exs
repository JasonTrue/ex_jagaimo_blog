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

  secrets_encryption_key =
    System.get_env("SECRETS_ENCRYPTION_KEY") ||
      raise """
      environment variable SECRETS_ENCRYPTION_KEY is missing.
      This encrypts at rest any sensitive field stored via ExJagaimoBlog.Crypto,
      currently just the per-blog S3 secret access key used by the image
      upload provider settings. Generate one with:
        mix run -e 'IO.puts(:crypto.strong_rand_bytes(32) |> Base.encode64())'
      """

  config :ex_jagaimo_blog, ExJagaimoBlog.Crypto, key: secrets_encryption_key

  smtp_relay =
    System.get_env("SMTP_RELAY") ||
      raise """
      environment variable SMTP_RELAY is missing.
      This is required so account confirmation, password reset, and magic
      link login emails can actually be delivered. For example: smtp.example.com
      """

  starttls = System.get_env("STARTTLS", "false") == "true"

  # gen_smtp's own tls_options default (just a TLS 1.0-1.2 version list, no
  # verify/cacerts/SNI) is incompatible with recent OTP releases, which
  # default :ssl client connections to verify: :verify_peer -- with no
  # cacerts supplied, that's rejected outright as an incompatible option
  # combination before any handshake is attempted, surfacing here as a
  # generic :tls_failed error regardless of the relay's actual TLS setup.
  # This is Swoosh.Adapters.SMTP's own documented fix for STARTTLS relays.
  tls_options =
    if starttls do
      [
        versions: [:"tlsv1.2", :"tlsv1.3"],
        verify: :verify_peer,
        cacerts: :public_key.cacerts_get(),
        server_name_indication: String.to_charlist(smtp_relay),
        depth: 99,
        customize_hostname_check: [
          match_fun: :public_key.pkix_verify_hostname_match_fun(:https)
        ]
      ]
    else
      []
    end

  config :ex_jagaimo_blog, ExJagaimoBlog.Mailer,
    adapter: Swoosh.Adapters.SMTP,
    relay: smtp_relay,
    username: System.get_env("SMTP_USERNAME"),
    password: System.get_env("SMTP_PASSWORD"),
    port: String.to_integer(System.get_env("SMTP_PORT") || "587"),
    tls: if(starttls, do: :always, else: :never),
    tls_options: tls_options,
    auth: :always
end

meili_url = System.get_env("MEILI_URL", "http://localhost:7700")
meili_master_key = System.get_env("MEILI_MASTER_KEY")

config :ex_jagaimo_blog,
       ExJagaimoBlog.Search,
       url: meili_url,
       api_key: meili_master_key

# Default for ExJagaimoBlog.Readonly.enabled?/0, until/unless enable/0 or
# disable/0 is called at runtime (see that module).
config :ex_jagaimo_blog, readonly_mode: System.get_env("READONLY_MODE", "false") in ~w(true 1)

# Only needed by instance_profile-mode blogs' direct-to-S3 uploads
# (ExJagaimoBlog.Images.Sts). Left alone (not forced to nil) when the env
# var is unset, since explicit_keys-mode blogs don't need it, this can be
# rolled out independently of the IAM role existing yet, and config/test.exs
# sets its own fixed test value that this must not clobber.
if role_arn = System.get_env("IMAGES_UPLOAD_ROLE_ARN") do
  config :ex_jagaimo_blog, images_upload_role_arn: role_arn
end

# Credentials for the providers ExJagaimoBlog.Summaries can use. Which one is
# active is chosen on the admin site settings page, which only accepts a
# provider whose credentials are set here. "aws" signs with the host's own AWS
# credentials, so it needs just a Claude Platform on AWS workspace ID.
if config_env() != :test do
  config :ex_jagaimo_blog, ExJagaimoBlog.Summaries,
    api_key: System.get_env("JAGAIMOBLOG_ANTHROPIC_API_KEY"),
    aws_workspace_id: System.get_env("ANTHROPIC_AWS_WORKSPACE_ID"),
    aws_region: System.get_env("ANTHROPIC_AWS_REGION", "us-west-2")
end
