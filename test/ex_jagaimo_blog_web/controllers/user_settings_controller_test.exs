defmodule ExJagaimoBlogWeb.UserSettingsControllerTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  describe "GET /users/settings" do
    setup :register_and_log_in_user

    test "renders the edit form with the page title", %{conn: conn} do
      conn = get(conn, ~p"/users/settings")

      assert html_response(conn, 200) =~ "<title>Account settings</title>"
    end

    @tag token_authenticated_at: NaiveDateTime.utc_now() |> NaiveDateTime.add(-30, :minute)
    test "redirects to log in with a flash naming the page when sudo mode has expired", %{
      conn: conn
    } do
      conn = get(conn, ~p"/users/settings")

      assert redirected_to(conn) == ~p"/users/log-in"

      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~
               "the page you were navigating to, \"Account settings\","
    end
  end

  describe "PUT /users/settings (update_bio)" do
    setup :register_and_log_in_user

    test "updates the user's biography", %{conn: conn, user: user} do
      conn =
        put(conn, ~p"/users/settings", %{
          "action" => "update_bio",
          "user" => %{"bio" => "<p>About me</p>"}
        })

      assert redirected_to(conn) == ~p"/users/settings"
      assert ExJagaimoBlog.Accounts.get_user!(user.id).bio == "<p>About me</p>"
    end
  end
end
