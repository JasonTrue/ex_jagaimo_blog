defmodule ExJagaimoBlog.Repo.Migrations.CreateRelatedPosts do
  use Ecto.Migration

  def change do
    create table(:related_posts, primary_key: false) do
      add :post_id, references(:posts, on_delete: :delete_all), primary_key: true
      add :related_post_id, references(:posts, on_delete: :delete_all), primary_key: true
      add :score, :float, null: false
    end

    create index(:related_posts, [:related_post_id])
  end
end
