defmodule ExJagaimoBlog.Repo.Migrations.AddCookieConsentEnabledToBlogs do
  use Ecto.Migration

  def change do
    alter table(:blogs) do
      add :cookie_consent_enabled, :boolean, default: false, null: false
    end
  end
end
