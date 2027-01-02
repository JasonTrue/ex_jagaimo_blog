defmodule ExJagaimoBlog.Repo.Migrations.CreatePages do
  use Ecto.Migration

  def change do
    create table(:pages) do
      add :blog_id, references(:blogs, on_delete: :delete_all), null: false
      add :title, :text, null: false
      add :slug, :text, null: false
      add :body, :text
      add :published, :boolean, null: false, default: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:pages, [:blog_id, :slug])
  end
end
