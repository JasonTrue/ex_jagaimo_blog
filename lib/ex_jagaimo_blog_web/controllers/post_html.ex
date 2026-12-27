defmodule ExJagaimoBlogWeb.PostHTML do
  use ExJagaimoBlogWeb, :html

  embed_templates "post_html/*"

  @doc """
  Builds the /archive path for the given selected tags, so the date filter
  form (and its "Clear" link) can preserve whatever tag filter is currently
  active instead of dropping it.
  """
  def archive_tags_path([]), do: ~p"/archive"
  def archive_tags_path(tags), do: ~p"/archive/tags/#{tags}"
end
