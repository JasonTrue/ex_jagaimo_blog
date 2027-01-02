defmodule ExJagaimoBlog.Repo.Migrations.AddStatusToComments do
  use Ecto.Migration

  def up do
    alter table(:comments) do
      add :status, :string, null: false, default: "pending"
    end

    flush()
    Enum.each(sql(), &execute/1)
  end

  def down do
    alter table(:comments) do
      remove :status
    end
  end

  # The old blog posted a notice as its owner when one post linked to another,
  # and left some without a name or an address. They become trackbacks, like
  # the rest.
  def sql do
    [
      """
      UPDATE comments c SET trackback_name = 'Trackback'
      FROM posts p JOIN blogs b ON b.id = p.blog_id
      WHERE c.commentable_type = 'Post' AND p.id = c.commentable_id
        AND coalesce(c.trackback_name, '') = ''
        AND (c.title_url ~ ('^https?://' || replace(b.host, '.', '\\.') || '/.')
          OR (coalesce(c.visitor_name, '') = '' AND coalesce(c.title_url, '') = ''))
      """,
      """
      UPDATE comments SET status = 'approved'
      WHERE coalesce(trackback_name, '') = ''
        AND (SELECT count(*) FROM regexp_matches(comment, 'href\\s*=', 'gi')) < 3
      """
    ]
  end
end
