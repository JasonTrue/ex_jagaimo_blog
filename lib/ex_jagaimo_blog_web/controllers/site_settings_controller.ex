defmodule ExJagaimoBlogWeb.SiteSettingsController do
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Settings

  import ExJagaimoBlogWeb.UserAuth, only: [require_authenticated_user: 2, require_admin_user: 2]

  plug :require_authenticated_user
  plug :require_admin_user

  def edit(conn, _params) do
    site_settings = Settings.get_site_settings()
    changeset = Settings.change_site_settings(site_settings)
    render(conn, "edit.html", changeset: changeset)
  end

  def update(conn, %{"site_settings" => site_settings_params}) do
    site_settings = Settings.get_site_settings()

    case Settings.update_site_settings(site_settings, site_settings_params) do
      {:ok, _site_settings} ->
        conn
        |> put_flash(:info, "Settings updated successfully.")
        |> redirect(to: ~p"/admin/settings")

      {:error, %Ecto.Changeset{} = changeset} ->
        render(conn, "edit.html", changeset: changeset)
    end
  end
end
