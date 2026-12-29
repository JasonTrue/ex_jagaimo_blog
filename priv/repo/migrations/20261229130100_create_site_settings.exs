defmodule ExJagaimoBlog.Repo.Migrations.CreateSiteSettings do
  use Ecto.Migration

  def up do
    create table(:site_settings) do
      add :image_upload_provider, :string, default: "none", null: false

      timestamps()
    end

    # Singleton row -- ExJagaimoBlog.Settings always operates on the first
    # (only) row rather than looking it up by a well-known id.
    execute "INSERT INTO site_settings (image_upload_provider, inserted_at, updated_at) VALUES ('none', NOW(), NOW())"
  end

  def down do
    drop table(:site_settings)
  end
end
