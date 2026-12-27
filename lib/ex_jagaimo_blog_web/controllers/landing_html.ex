defmodule ExJagaimoBlogWeb.LandingHTML do
  use ExJagaimoBlogWeb, :html

  embed_templates "landing_html/*"

  @doc """
  Maps a tag cloud weight (see `ExJagaimoBlog.Tags.normalize_tag_sizes/1`,
  scaled 0-10) to a daisyUI badge size class, so more-used tags render
  visually larger without relying on raw font-size overrides that would
  overflow a badge's fixed height.
  """
  def tag_badge_size_class(weight) when weight >= 7, do: "badge-lg"
  def tag_badge_size_class(weight) when weight >= 4, do: "badge-md"
  def tag_badge_size_class(weight) when weight >= 1, do: "badge-sm"
  def tag_badge_size_class(_weight), do: "badge-xs"
end
