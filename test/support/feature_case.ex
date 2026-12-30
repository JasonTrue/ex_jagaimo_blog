defmodule ExJagaimoBlogWeb.FeatureCase do
  @moduledoc """
  Case template for browser-driven feature tests, backed by
  `PhoenixTest.Playwright.Case` (a real, headless Chromium browser), as
  opposed to `ExJagaimoBlogWeb.ConnCase`/`Phoenix.LiveViewTest`'s
  no-browser simulation. Reach for this only when a test needs something
  LiveViewTest cannot exercise -- real JS (drag-and-drop, clipboard
  paste, `:external` uploads going straight to a presigned URL) rather
  than Elixir-side rendering.

      use ExJagaimoBlogWeb.FeatureCase, async: true
  """

  use ExUnit.CaseTemplate

  using opts do
    quote do
      use PhoenixTest.Playwright.Case, unquote(opts)
      use ExJagaimoBlogWeb, :verified_routes

      import ExJagaimoBlog.Factory
      import ExJagaimoBlogWeb.FeatureCase
    end
  end

  @doc """
  Logs `user` in by adding a signed session cookie to the browser
  context, the same way `ExJagaimoBlogWeb.ConnCase.log_in_user/2` does
  for a plain `Plug.Conn` -- there's no login form to drive here since
  that's not what these tests are about.
  """
  def log_in_user(conn, user) do
    token = ExJagaimoBlog.Accounts.generate_user_session_token(user)

    PhoenixTest.Playwright.add_session_cookie(
      conn,
      [value: %{user_token: token}],
      ExJagaimoBlogWeb.Endpoint.session_options()
    )
  end
end
