if Application.compile_env(:ex_jagaimo_blog, :sql_sandbox) do
  defmodule ExJagaimoBlogWeb.SandboxOnMount do
    @moduledoc """
    Lets a LiveView mounted over a real browser's websocket (driven by
    PhoenixTest.Playwright, a separate OS process) share the test's own
    Ecto sandbox connection. Only compiled in when
    config :ex_jagaimo_blog, :sql_sandbox is true (test env only). See
    `Phoenix.Ecto.SQL.Sandbox`'s "Acceptance tests with LiveViews" docs.
    """
    import Phoenix.LiveView
    import Phoenix.Component

    def on_mount(:default, _params, _session, socket) do
      socket =
        assign_new(socket, :phoenix_ecto_sandbox, fn ->
          if connected?(socket), do: get_connect_info(socket, :user_agent)
        end)

      Phoenix.Ecto.SQL.Sandbox.allow(
        socket.assigns.phoenix_ecto_sandbox,
        Ecto.Adapters.SQL.Sandbox
      )

      {:cont, socket}
    end
  end
end
