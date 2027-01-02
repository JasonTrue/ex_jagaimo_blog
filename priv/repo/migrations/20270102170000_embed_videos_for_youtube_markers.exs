defmodule ExJagaimoBlog.Repo.Migrations.EmbedVideosForYoutubeMarkers do
  @moduledoc """
  Posts from the old blog have markers such as `[YouTube:4-NKEJfnKTU]`, which a
  plugin used to replace. Replaces them with the HTML that the editor writes.
  """
  use Ecto.Migration

  @marker ~S"\[\s*youtube\s*:\s*([A-Za-z0-9_-]{11})\s*\]"

  def up, do: execute(sql())
  def down, do: :ok

  def video(id) do
    ~s(<div data-youtube-video=""><iframe src="https://www.youtube-nocookie.com/embed/#{id}" ) <>
      ~s(title="YouTube video" loading="lazy" referrerpolicy="strict-origin-when-cross-origin" ) <>
      ~s(allow="encrypted-media; fullscreen; picture-in-picture" allowfullscreen="true"></iframe></div>)
  end

  # The digest (see `SocialCards.content_digest/1`) says which text an AI
  # summary was made from, and the text hasn't really changed.
  def sql do
    """
    WITH converted AS (
      SELECT id, story AS old, regexp_replace(
        regexp_replace(story, '<p>\\s*#{@marker}\\s*</p>', '#{video("\\1")}', 'gi'),
        '#{@marker}', '#{video("\\1")}', 'gi'
      ) AS new
      FROM posts WHERE story ~* '#{@marker}'
    )
    UPDATE posts SET
      story = converted.new,
      generated_summary_digest = CASE
        WHEN generated_summary_digest = #{digest("converted.old")} THEN #{digest("converted.new")}
        ELSE generated_summary_digest
      END
    FROM converted WHERE posts.id = converted.id
    """
  end

  defp digest(story) do
    "encode(sha256(convert_to(coalesce(title, ''), 'UTF8') || decode('00', 'hex') || " <>
      "convert_to(#{story}, 'UTF8')), 'hex')"
  end
end
