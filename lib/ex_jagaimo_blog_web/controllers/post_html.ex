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

  @doc """
  The "self" link for an archive atom feed: the current request path,
  with `_format=atom` forced into the query string regardless of
  whether the request actually arrived via that param or an Accept
  header, so the link still resolves to atom if fetched plainly later.
  """
  def archive_atom_self_url(conn) do
    query = conn.query_params |> Map.put("_format", "atom") |> URI.encode_query()

    absolute_url(conn, conn.request_path <> "?" <> query)
  end

  @doc """
  The "alternate" (html) link for an archive atom feed: the same request
  path and filters, with the atom-only `_format` param dropped.
  """
  def archive_html_alternate_url(conn) do
    query = conn.query_params |> Map.delete("_format") |> URI.encode_query()

    path = if query == "", do: conn.request_path, else: conn.request_path <> "?" <> query

    absolute_url(conn, path)
  end
end
