defmodule ExJagaimoBlog.Repo.Migrations.RemoveDraftTokenFromImages do
  use Ecto.Migration

  # Every post_embed image now has a real post_id from the moment of
  # upload (see ExJagaimoBlog.Blogs.create_draft_post/2), so draft_token
  # is no longer needed -- confirmed zero rows reference it in production
  # before this migration.
  def change do
    drop index(:images, [:draft_token])

    alter table(:images) do
      remove :draft_token, :string
    end
  end
end
