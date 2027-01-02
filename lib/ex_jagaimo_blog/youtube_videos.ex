defmodule ExJagaimoBlog.YoutubeVideos do
  @moduledoc """
  Keeps track of which posts, pages and author biographies contain a YouTube
  player, so that finding out doesn't mean searching all of their text.
  """
  import Ecto.Changeset

  @player ~r{<iframe[^>]+youtube(-nocookie)?\.com/embed/}i

  @doc "Sets `has_youtube_video` from the HTML in `field`, if that's being changed."
  def put_has_youtube_video(changeset, field) do
    case fetch_change(changeset, field) do
      {:ok, html} -> put_change(changeset, :has_youtube_video, (html || "") =~ @player)
      :error -> changeset
    end
  end
end
