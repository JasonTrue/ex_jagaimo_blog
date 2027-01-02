ExUnit.start()
{:ok, _} = Application.ensure_all_started(:ex_machina)
{:ok, _} = PhoenixTest.Playwright.Supervisor.start_link()
Application.put_env(:phoenix_test, :base_url, ExJagaimoBlogWeb.Endpoint.url())

Ecto.Adapters.SQL.Sandbox.mode(ExJagaimoBlog.Repo, :manual)

{:ok, _} = ExJagaimoBlog.ObanSonarStub.start_link()
