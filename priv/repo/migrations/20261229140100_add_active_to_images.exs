defmodule ExJagaimoBlog.Repo.Migrations.AddActiveToImages do
  use Ecto.Migration

  def change do
    alter table(:images) do
      add :active, :boolean, default: false, null: false
    end

    # At most one active favicon per blog -- hero (and any future type)
    # allows 0..n active images, so only favicon needs this guarantee.
    create unique_index(:images, [:blog_id],
             where: "type = 'favicon' AND active",
             name: :images_one_active_favicon_per_blog
           )

    # Backfill: the most-recently-uploaded image of each (blog_id, type)
    # becomes active, mirroring the pre-existing "show the latest" behavior
    # so no blog's favicon/hero silently disappears after this migration.
    execute(
      """
      UPDATE images
      SET active = true
      WHERE id IN (
        SELECT DISTINCT ON (blog_id, type) id
        FROM images
        ORDER BY blog_id, type, inserted_at DESC, id DESC
      )
      """,
      "UPDATE images SET active = false"
    )
  end
end
