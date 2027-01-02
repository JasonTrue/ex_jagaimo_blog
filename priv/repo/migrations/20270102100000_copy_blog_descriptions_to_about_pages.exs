defmodule ExJagaimoBlog.Repo.Migrations.CopyBlogDescriptionsToAboutPages do
  use Ecto.Migration

  # blogs.description stays for now: the release that's running while this
  # migrates still reads it. Drop it in a later release.
  def up, do: execute(copy_sql())

  # The pages may have been edited since, so they're kept.
  def down, do: :ok

  # The editor saves an empty text as "<p></p>", which isn't worth a page.
  def copy_sql do
    """
    INSERT INTO pages (blog_id, title, slug, body, published, inserted_at, updated_at)
    SELECT id, 'About', 'about', description, true,
           now() AT TIME ZONE 'utc', now() AT TIME ZONE 'utc'
    FROM blogs
    WHERE regexp_replace(description, '<(?!img)[^>]*>', '', 'gi') ~ '\\S'
    ON CONFLICT (blog_id, slug) DO NOTHING
    """
  end
end
