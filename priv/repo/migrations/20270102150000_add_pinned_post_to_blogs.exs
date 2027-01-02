defmodule ExJagaimoBlog.Repo.Migrations.AddPinnedPostToBlogs do
  use Ecto.Migration

  def change do
    alter table(:blogs) do
      add :pinned_post_id, references(:posts, on_delete: :nilify_all)
    end

    create index(:blogs, [:pinned_post_id])
  end
end
