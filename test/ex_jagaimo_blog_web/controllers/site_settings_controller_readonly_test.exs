defmodule ExJagaimoBlogWeb.SiteSettingsControllerReadonlyTest do
  # Separate from site_settings_controller_test.exs, which runs async: true
  # -- ExJagaimoBlog.Readonly holds process-independent global state, so
  # this can't run concurrently with anything else touching it.
  use ExJagaimoBlogWeb.ConnCase, async: false

  alias ExJagaimoBlog.Settings

  setup do
    on_exit(fn -> ExJagaimoBlog.Readonly.reset!() end)
  end

  test "rejects updating settings while readonly mode is active", %{conn: conn} do
    admin = insert(:user, is_admin: true)
    conn = log_in_user(conn, admin)
    ExJagaimoBlog.Readonly.enable()

    conn =
      put(conn, ~p"/admin/settings", %{
        "site_settings" => %{"image_upload_provider" => "s3"}
      })

    assert redirected_to(conn) == ~p"/admin/settings"
    assert Settings.get_site_settings().image_upload_provider == "none"
  end
end
