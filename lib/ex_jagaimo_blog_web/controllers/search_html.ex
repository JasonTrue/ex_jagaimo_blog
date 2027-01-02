defmodule ExJagaimoBlogWeb.SearchHTML do
  use ExJagaimoBlogWeb, :html

  alias ExJagaimoBlog.TimeZones

  embed_templates "search_html/*"

  @snippet_length 220

  @doc """
  Builds the permalink path for a raw Meilisearch hit map (rather than a
  `%Post{}`, since a hit doesn't round-trip through Ecto). `publish_at` is
  stored in the index as a unix timestamp; see `Post.to_search_doc/1`.
  """
  def search_result_permalink_path(%{"slug" => slug, "publish_at" => publish_at} = hit) do
    published_at = publish_at |> DateTime.from_unix!() |> TimeZones.shift(hit["time_zone"])
    "/archive/#{published_at.year}/#{published_at.month}/#{published_at.day}/#{slug}"
  end

  @doc """
  A short plain-text excerpt of a hit's story, for the results list.
  """
  def search_result_snippet(%{"story_text" => story_text}) when is_binary(story_text) do
    if String.length(story_text) > @snippet_length do
      String.slice(story_text, 0, @snippet_length) <> "…"
    else
      story_text
    end
  end

  def search_result_snippet(_hit), do: ""
end
