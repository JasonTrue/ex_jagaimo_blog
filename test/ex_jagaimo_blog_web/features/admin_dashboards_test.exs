defmodule ExJagaimoBlogWeb.Features.AdminDashboardsTest do
  @moduledoc """
  Real-browser check that both dashboards connect over their own assets and
  LiveView socket, which request-level tests don't exercise.
  """
  use ExJagaimoBlogWeb.FeatureCase, async: true

  setup %{conn: conn} do
    token =
      :user |> insert(is_admin: true) |> ExJagaimoBlog.Accounts.generate_user_session_token()

    conn =
      PhoenixTest.Playwright.add_session_cookie(
        conn,
        [value: %{user_token: token}, domain: "localhost", path: "/"],
        ExJagaimoBlogWeb.Endpoint.session_options()
      )

    {:ok, conn: conn}
  end

  test "an admin reaches the Phoenix dashboard from /admin", %{conn: conn} do
    conn
    |> visit("/admin")
    |> click_link("Phoenix dashboard")
    |> assert_has("[data-phx-main].phx-connected")
    |> assert_has("h5", text: "System information")
  end

  test "an admin reaches the Oban dashboard from /admin", %{conn: conn} do
    conn
    |> visit("/admin")
    |> click_link("Oban dashboard")
    |> assert_has("[data-phx-main].phx-connected")
    |> assert_has("#jobs-page")
  end
end
