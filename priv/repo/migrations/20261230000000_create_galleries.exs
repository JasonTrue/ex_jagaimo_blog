defmodule ExJagaimoBlog.Repo.Migrations.CreateGalleries do
  use Ecto.Migration

  def change do
    create table(:galleries) do
      add :blog_id, references(:blogs, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all)
      add :kind, :string, null: false
      add :name, :string, null: false
      add :slug, :string, null: false
      add :single_active, :boolean, default: false, null: false

      timestamps()
    end

    create unique_index(:galleries, [:blog_id, :slug])

    # At most one favicon gallery, and one hero gallery, per blog; at most
    # one author_bio gallery per (blog, author) pair. "custom" galleries
    # (not built yet) have no such constraint.
    create unique_index(:galleries, [:blog_id],
             where: "kind = 'favicon'",
             name: :galleries_one_favicon_per_blog
           )

    create unique_index(:galleries, [:blog_id],
             where: "kind = 'hero'",
             name: :galleries_one_hero_per_blog
           )

    create unique_index(:galleries, [:blog_id, :user_id],
             where: "kind = 'author_bio'",
             name: :galleries_one_author_bio_per_blog_author
           )

    create index(:galleries, [:user_id])

    alter table(:images) do
      # :restrict, not :delete_all/:nilify_all -- gallery deletion isn't
      # designed yet, so a DB-level gallery delete should fail loudly
      # rather than silently orphan or cascade-delete image rows.
      add :gallery_id, references(:galleries, on_delete: :restrict)
    end

    create index(:images, [:gallery_id])

    # Backfill: one favicon gallery and one hero gallery per blog that
    # already has an image of that type; one author_bio gallery per
    # (blog_id, user_id) that already has an author_bio image. Then point
    # each existing image's gallery_id at the gallery that now owns it.
    # post_embed images, and the (currently unused) literal "gallery"
    # type, are left with gallery_id = NULL -- out of scope for this
    # change.
    execute(
      """
      INSERT INTO galleries (blog_id, kind, name, slug, single_active, inserted_at, updated_at)
      SELECT DISTINCT blog_id, 'favicon', 'Favicon', 'favicon', true, now(), now()
      FROM images WHERE type = 'favicon'
      """,
      "DELETE FROM galleries WHERE kind = 'favicon'"
    )

    execute(
      """
      INSERT INTO galleries (blog_id, kind, name, slug, single_active, inserted_at, updated_at)
      SELECT DISTINCT blog_id, 'hero', 'Hero Images', 'hero', false, now(), now()
      FROM images WHERE type = 'hero'
      """,
      "DELETE FROM galleries WHERE kind = 'hero'"
    )

    execute(
      """
      INSERT INTO galleries (blog_id, user_id, kind, name, slug, single_active, inserted_at, updated_at)
      SELECT DISTINCT blog_id, user_id, 'author_bio', 'Author bio', 'author-bio-' || user_id, false, now(), now()
      FROM images WHERE type = 'author_bio' AND user_id IS NOT NULL
      """,
      "DELETE FROM galleries WHERE kind = 'author_bio'"
    )

    execute(
      """
      UPDATE images
      SET gallery_id = g.id
      FROM galleries g
      WHERE images.type = 'favicon' AND g.blog_id = images.blog_id AND g.kind = 'favicon'
      """,
      "UPDATE images SET gallery_id = NULL WHERE type = 'favicon'"
    )

    execute(
      """
      UPDATE images
      SET gallery_id = g.id
      FROM galleries g
      WHERE images.type = 'hero' AND g.blog_id = images.blog_id AND g.kind = 'hero'
      """,
      "UPDATE images SET gallery_id = NULL WHERE type = 'hero'"
    )

    execute(
      """
      UPDATE images
      SET gallery_id = g.id
      FROM galleries g
      WHERE images.type = 'author_bio' AND images.user_id = g.user_id
        AND g.blog_id = images.blog_id AND g.kind = 'author_bio'
      """,
      "UPDATE images SET gallery_id = NULL WHERE type = 'author_bio'"
    )
  end
end
