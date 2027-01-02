defmodule ExJagaimoBlog.SettingsUnconfiguredProviderTest do
  # Not async: changes global application config.
  use ExJagaimoBlog.DataCase, async: false

  alias ExJagaimoBlog.Settings

  setup do
    original = Application.get_env(:ex_jagaimo_blog, ExJagaimoBlog.Summaries)
    on_exit(fn -> Application.put_env(:ex_jagaimo_blog, ExJagaimoBlog.Summaries, original) end)
  end

  test "a provider without credentials can't be selected" do
    Application.put_env(:ex_jagaimo_blog, ExJagaimoBlog.Summaries, [])

    assert {:error, changeset} =
             Settings.update_site_settings(Settings.get_site_settings(), %{
               summary_provider: "aws"
             })

    assert "has no credentials configured on this server" in errors_on(changeset).summary_provider
  end

  test "losing the credentials later doesn't block saving other settings" do
    {:ok, settings} =
      Settings.update_site_settings(Settings.get_site_settings(), %{summary_provider: "aws"})

    Application.put_env(:ex_jagaimo_blog, ExJagaimoBlog.Summaries, [])
    assert {:ok, _} = Settings.update_site_settings(settings, %{image_upload_provider: "s3"})
  end
end
