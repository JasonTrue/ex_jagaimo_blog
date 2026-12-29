defmodule ExJagaimoBlog.Settings do
  @moduledoc """
  The Settings context: a singleton `site_settings` row holding app-wide,
  admin-editable configuration (currently just `image_upload_provider`).
  """

  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.Settings.SiteSettings

  @doc """
  Returns the singleton site settings row, seeded by migration.
  """
  def get_site_settings do
    Repo.one!(SiteSettings)
  end

  def change_site_settings(%SiteSettings{} = site_settings, attrs \\ %{}) do
    SiteSettings.changeset(site_settings, attrs)
  end

  def update_site_settings(%SiteSettings{} = site_settings, attrs) do
    site_settings
    |> SiteSettings.changeset(attrs)
    |> Repo.update()
  end
end
