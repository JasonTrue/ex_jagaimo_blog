defmodule ExJagaimoBlog.Repo.Migrations.CreatePostRevisions do
  use Ecto.Migration

  def change do
    create table(:post_revisions) do
      add :post_id, references(:posts, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :nilify_all)
      add :title, :text
      add :story, :text
      add :story_delta, :map
      add :summary, :text
      add :saved, :boolean, null: false, default: false

      timestamps(type: :utc_datetime)
    end

    create index(:post_revisions, [:post_id, :id])
    create index(:post_revisions, [:user_id])
  end
end
