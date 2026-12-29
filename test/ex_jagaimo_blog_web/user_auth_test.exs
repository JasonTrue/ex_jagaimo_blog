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
end
