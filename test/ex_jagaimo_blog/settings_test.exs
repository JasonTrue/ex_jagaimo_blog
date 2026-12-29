defmodule ExJagaimoBlog.SettingsTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Settings

  describe "get_site_settings/0" do
    test "returns the singleton row, seeded by migration with image_upload_provider: \"none\"" do
      settings = Settings.get_site_settings()

      assert settings.image_upload_provider == "none"
    end
  end

  describe "update_site_settings/1" do
    test "updates image_upload_provider to a valid value" do
      settings = Settings.get_site_settings()

      assert {:ok, updated} =
               Settings.update_site_settings(settings, %{image_upload_provider: "s3"})

      assert updated.image_upload_provider == "s3"
      assert Settings.get_site_settings().image_upload_provider == "s3"
    end

    test "rejects an unrecognized image_upload_provider value" do
      settings = Settings.get_site_settings()

      assert {:error, changeset} =
               Settings.update_site_settings(settings, %{image_upload_provider: "dropbox"})

      assert "is invalid" in errors_on(changeset).image_upload_provider
    end
  end

  describe "change_site_settings/1" do
    test "returns a changeset for the given site settings" do
      settings = Settings.get_site_settings()

      assert %Ecto.Changeset{} = Settings.change_site_settings(settings)
    end
  end
end
