defmodule ExJagaimoBlog.Repo.Migrations.CreateImages do
  use Ecto.Migration

  def change do
    create table(:images) do
      add :user_id, references(:users, on_delete: :nilify_all)
      add :blog_id, references(:blogs, on_delete: :delete_all), null: false
      add :post_id, references(:posts, on_delete: :nilify_all)
      add :type, :string, null: false
      add :uuid, :string, null: false
      add :s3_key, :string, null: false
      add :alt_text, :string
      add :content_type, :string
      add :byte_size, :integer

      timestamps()
    end

    create unique_index(:images, [:uuid])
    create index(:images, [:blog_id, :type])
    create index(:images, [:post_id])
  end
end
