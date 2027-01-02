defmodule ExJagaimoBlogWeb.AdminControllerTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  @dashboards ["/admin/dashboard/home", "/admin/oban/jobs"]

  test "GET /admin links an admin to the settings and both dashboards", %{conn: conn} do
    conn = conn |> log_in_user(insert(:user, is_admin: true)) |> get(~p"/admin")
    html = html_response(conn, 200)

    assert html =~ "<title>Admin</title>"

    for path <- ["/admin/settings", "/admin/dashboard", "/admin/oban"] do
      assert [_] = html |> Floki.parse_document!() |> Floki.find(~s(a[href="#{path}"]))
    end
  end

  for path <- ["/admin" | @dashboards] do
    test "GET #{path} is forbidden for a non-admin", %{conn: conn} do
      conn = conn |> log_in_user(insert(:user, is_admin: false)) |> get(unquote(path))
      assert html_response(conn, 403)
    end

    test "GET #{path} redirects to log in when not authenticated", %{conn: conn} do
      assert conn |> get(unquote(path)) |> redirected_to() == ~p"/users/log-in"
    end
  end

  for path <- @dashboards do
    test "an admin can open #{path}", %{conn: conn} do
      conn = log_in_user(conn, insert(:user, is_admin: true))
      assert {:ok, _view, _html} = live(conn, unquote(path))
    end

    test "#{path} refuses to connect once the user is no longer an admin", %{conn: conn} do
      user = insert(:user, is_admin: true)
      conn = conn |> log_in_user(user) |> get(unquote(path))
      assert html_response(conn, 200)

      user |> Ecto.Changeset.change(is_admin: false) |> ExJagaimoBlog.Repo.update!()

      assert {:error, {:redirect, %{to: "/"}}} = live(conn)
    end

    test "#{path} refuses to connect once the session is no longer valid", %{conn: conn} do
      conn = conn |> log_in_user(insert(:user, is_admin: true)) |> get(unquote(path))
      assert html_response(conn, 200)

      conn |> get_session(:user_token) |> ExJagaimoBlog.Accounts.delete_user_session_token()

      assert {:error, {:redirect, %{to: "/"}}} = live(conn)
    end
  end

  test "dashboards are only available under /admin", %{conn: conn} do
    conn = conn |> log_in_user(insert(:user, is_admin: true)) |> get("/dashboard/home")
    assert response(conn, 404)
  end
end
