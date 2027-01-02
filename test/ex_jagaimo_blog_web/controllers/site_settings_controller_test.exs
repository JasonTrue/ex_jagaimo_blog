defmodule ExJagaimoBlogWeb.SiteSettingsControllerTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlog.Settings

  describe "GET /admin/settings" do
    test "renders the edit form for an admin", %{conn: conn} do
      admin = insert(:user, is_admin: true)
      conn = log_in_user(conn, admin)

      conn = get(conn, ~p"/admin/settings")

      assert html_response(conn, 200) =~ "image_upload_provider"
    end

    test "returns 403 for a non-admin authenticated user", %{conn: conn} do
      user = insert(:user, is_admin: false)
      conn = log_in_user(conn, user)

      conn = get(conn, ~p"/admin/settings")

      assert html_response(conn, 403)
    end

    test "redirects to log in when not authenticated", %{conn: conn} do
      conn = get(conn, ~p"/admin/settings")

      assert redirected_to(conn) == ~p"/users/log-in"
    end

    test "sets a page title", %{conn: conn} do
      admin = insert(:user, is_admin: true)
      conn = log_in_user(conn, admin)

      conn = get(conn, ~p"/admin/settings")

      assert html_response(conn, 200) =~ "<title>Site settings</title>"
    end
  end

  describe "PUT /admin/settings" do
    test "updates image_upload_provider for an admin", %{conn: conn} do
      admin = insert(:user, is_admin: true)
      conn = log_in_user(conn, admin)

      conn =
        put(conn, ~p"/admin/settings", %{
          "site_settings" => %{"image_upload_provider" => "s3"}
        })

      assert redirected_to(conn) == ~p"/admin/settings"
      assert Settings.get_site_settings().image_upload_provider == "s3"
    end

    test "lets an admin switch the summary provider", %{conn: conn} do
      conn = log_in_user(conn, insert(:user, is_admin: true))
      html = html_response(get(conn, ~p"/admin/settings"), 200)
      assert html =~ "site_settings[summary_provider]"

      put(conn, ~p"/admin/settings", %{"site_settings" => %{"summary_provider" => "aws"}})
      assert Settings.get_site_settings().summary_provider == "aws"
    end

    test "is forbidden for a non-admin authenticated user", %{conn: conn} do
      user = insert(:user, is_admin: false)
      conn = log_in_user(conn, user)

      conn =
        put(conn, ~p"/admin/settings", %{
          "site_settings" => %{"image_upload_provider" => "s3"}
        })

      assert html_response(conn, 403)
      assert Settings.get_site_settings().image_upload_provider == "none"
    end

    test "keeps the page title when the update is invalid", %{conn: conn} do
      admin = insert(:user, is_admin: true)
      conn = log_in_user(conn, admin)

      conn =
        put(conn, ~p"/admin/settings", %{
          "site_settings" => %{"image_upload_provider" => "not-a-real-provider"}
        })

      assert html_response(conn, 200) =~ "<title>Site settings</title>"
    end
  end
end
