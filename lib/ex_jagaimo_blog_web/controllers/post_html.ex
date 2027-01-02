defmodule ExJagaimoBlogWeb.PostHTML do
  use ExJagaimoBlogWeb, :html

  import ExJagaimoBlogWeb.CommentList
  import ExJagaimoBlogWeb.PageLinks
  import ExJagaimoBlogWeb.ReadingTimeLabel
  import ExJagaimoBlogWeb.RelatedPostsList
  import ExJagaimoBlogWeb.ShareDialog

  embed_templates "post_html/*"

  attr :revision, :map, required: true
  attr :blog, :map, required: true

  @doc "When a version was written, by whom, and whether it was saved or autosaved."
  def revision_details(assigns) do
    ~H"""
    {saved_time(@revision.updated_at, @blog)}
    <span :if={@revision.user}>&middot; {@revision.user.name}</span>
    <span :if={!@revision.saved}>&middot; {gettext("Autosaved")}</span>
    """
  end

  @doc """
  Builds the /archive path for the given selected tags, so the date filter
  form (and its "Clear" link) can preserve whatever tag filter is currently
  active instead of dropping it.
  """
  def archive_tags_path([]), do: ~p"/archive"
  def archive_tags_path(tags), do: ~p"/archive/tags/#{tags}"

  @doc """
  The "self" link for an archive atom feed: the current request path,
  unchanged if it already ends in ".atom" (already unambiguous), or
  else with `_format=atom` forced into the query string regardless of
  whether the request actually arrived via that param or an Accept
  header, so the link still resolves to atom if fetched plainly later.
  """
  def archive_atom_self_url(conn), do: absolute_url(conn, archive_atom_path(conn))

  def archive_atom_id(conn), do: feed_id(conn, archive_atom_path(conn))

  defp archive_atom_path(conn) do
    if String.ends_with?(conn.request_path, ".atom") do
      conn.request_path <> query_suffix(conn, drop: ["_format"])
    else
      query = conn.query_params |> Map.put("_format", "atom") |> URI.encode_query()
      conn.request_path <> "?" <> query
    end
  end

  @doc """
  The "alternate" (html) link for an archive atom feed: the same request
  path and filters, with a ".atom" path suffix or an atom-only
  `_format` query param (whichever got us here) dropped.
  """
  def archive_html_alternate_url(conn) do
    path = String.replace_suffix(conn.request_path, ".atom", "")

    absolute_url(conn, path <> query_suffix(conn, drop: ["_format"]))
  end

  defp query_suffix(conn, drop: keys) do
    case conn.query_params |> Map.drop(keys) |> URI.encode_query() do
      "" -> ""
      query -> "?" <> query
    end
  end
end
