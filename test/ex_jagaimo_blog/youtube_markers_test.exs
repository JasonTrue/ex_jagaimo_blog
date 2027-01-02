defmodule ExJagaimoBlog.YoutubeMarkersTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.SocialCards

  alias ExJagaimoBlog.Repo.Migrations.EmbedVideosForYoutubeMarkers

  # It's loaded already if this test run has just migrated the database.
  Code.ensure_loaded?(EmbedVideosForYoutubeMarkers) ||
    Code.require_file("priv/repo/migrations/20270102170000_embed_videos_for_youtube_markers.exs")

  defp convert(story, attrs \\ []) do
    post = insert(:post, [story: story] ++ attrs)
    Repo.query!(EmbedVideosForYoutubeMarkers.sql())
    Repo.reload!(post)
  end

  test "old markers become videos, in a paragraph or not, with or without spaces" do
    video = EmbedVideosForYoutubeMarkers.video("4-NKEJfnKTU")
    assert convert("<p>a</p> <p>[YouTube:4-NKEJfnKTU]</p>").story == "<p>a</p> #{video}"
    assert convert("<p>a</p>[ youtube : 4-NKEJfnKTU ]<br>").story == "<p>a</p>#{video}<br>"
    assert convert("<p>[YouTube]</p><p>[:P]</p>").story == "<p>[YouTube]</p><p>[:P]</p>"
  end

  test "an AI summary that was current stays current" do
    story = "<p>Café</p><p>[YouTube:4-NKEJfnKTU]</p>"
    digest = SocialCards.content_digest(%ExJagaimoBlog.Blogs.Post{title: "桜", story: story})
    summary = [title: "桜", generated_summary: "Trees.", generated_summary_digest: digest]

    assert story |> convert(summary) |> SocialCards.current_generated_summary() == "Trees."

    stale = Keyword.put(summary, :generated_summary_digest, "old")
    assert convert(story, stale).generated_summary_digest == "old"
  end
end
