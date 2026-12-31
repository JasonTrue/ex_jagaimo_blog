defmodule ExJagaimoBlog.Repo.Migrations.AddStatusToPosts do
  use Ecto.Migration

  def up do
    alter table(:posts) do
      add :status, :string, null: false, default: "draft"
    end

    # Every existing row was already public under the old no-draft-concept
    # behavior (see ExJagaimoBlog.Blogs.query_posts/0) -- without this,
    # the new default would silently draft every post already live.
    execute("UPDATE posts SET status = 'published'")
  end

  def down do
    alter table(:posts) do
      remove :status
    end
  end
end
