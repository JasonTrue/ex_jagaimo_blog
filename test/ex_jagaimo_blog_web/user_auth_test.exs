defmodule ExJagaimoBlogWeb.UserAuthTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlog.Accounts.Scope
  alias ExJagaimoBlogWeb.UserAuth

  describe "require_admin_user/2" do
    test "passes the conn through unchanged for an admin user", %{conn: conn} do
      admin = insert(:user, is_admin: true)

      conn =
        conn |> Plug.Test.init_test_session(%{}) |> assign(:current_scope, Scope.for_user(admin))

      result = UserAuth.require_admin_user(conn, [])

      refute result.halted
    end

    test "halts with a 403 for a non-admin user", %{conn: conn} do
      user = insert(:user, is_admin: false)

      conn =
        conn |> Plug.Test.init_test_session(%{}) |> assign(:current_scope, Scope.for_user(user))

      result = UserAuth.require_admin_user(conn, [])

      assert result.halted
      assert result.status == 403
    end

    test "halts with a 403 when there is no current user", %{conn: conn} do
      conn = conn |> Plug.Test.init_test_session(%{}) |> assign(:current_scope, nil)

      result = UserAuth.require_admin_user(conn, [])

      assert result.halted
      assert result.status == 403
    end
  end

  describe "require_sudo_mode/2" do
    defp conn_with_authenticated_at(conn, authenticated_at) do
      user = insert(:user)
      user = %{user | authenticated_at: authenticated_at}

      conn
      |> Plug.Test.init_test_session(%{})
      |> Phoenix.Controller.fetch_flash()
      |> assign(:current_scope, Scope.for_user(user))
    end

    test "passes the conn through unchanged when sudo mode is active", %{conn: conn} do
      conn = conn_with_authenticated_at(conn, NaiveDateTime.utc_now())

      result = UserAuth.require_sudo_mode(conn, [])

      refute result.halted
    end

    test "redirects to log in with a flash naming the page when sudo mode has expired", %{
      conn: conn
    } do
      conn =
        conn
        |> conn_with_authenticated_at(NaiveDateTime.utc_now() |> NaiveDateTime.add(-30, :minute))
        |> assign(:title, "Account settings")

      result = UserAuth.require_sudo_mode(conn, [])

      assert result.halted
      assert redirected_to(result) == ~p"/users/log-in"

      assert Phoenix.Flash.get(result.assigns.flash, :error) =~
               "the page you were navigating to, \"Account settings\","
    end

    test "falls back to a generic phrase when no title is assigned", %{conn: conn} do
      conn =
        conn
        |> conn_with_authenticated_at(NaiveDateTime.utc_now() |> NaiveDateTime.add(-30, :minute))

      result = UserAuth.require_sudo_mode(conn, [])

      assert result.halted
      message = Phoenix.Flash.get(result.assigns.flash, :error)
      assert message =~ "this page"
      refute message =~ ~s("")
    end
  end
end
