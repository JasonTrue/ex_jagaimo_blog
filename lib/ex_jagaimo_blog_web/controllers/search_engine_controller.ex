defmodule ExJagaimoBlogWeb.SearchEngineController do
  @moduledoc """
  Serves each blog's `/sitemap.xml`, and the `/robots.txt` that points to it.
  """
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.Pages

  import ExJagaimoBlogWeb.CacheHeaders
  import ExJagaimoBlogWeb.CommonViewHelpers
  import ExJagaimoBlogWeb.Helpers.BlogHelper

  plug :put_blog_assign

  def sitemap(%{assigns: %{blog: %Blog{} = blog}} = conn, _params) do
    posts =
      for post <- Blogs.list_sitemap_posts(blog), do: {permalink_url(conn, post), post.updated_at}

    authors =
      for id <- Blogs.list_sitemap_author_ids(blog),
          do: {absolute_url(conn, ~p"/authors/#{id}"), nil}

    pages =
      for page <- Pages.list_published_pages(blog),
          do: {absolute_url(conn, ~p"/pages/#{page}"), page.updated_at}

    conn
    |> cache_publicly()
    |> put_resp_content_type("application/xml")
    |> send_resp(200, [
      ~s(<?xml version="1.0" encoding="UTF-8"?>\n),
      ~s(<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n),
      Enum.map([{absolute_url(conn, ~p"/"), nil}] ++ pages ++ posts ++ authors, &sitemap_entry/1),
      "</urlset>\n"
    ])
  end

  def sitemap(conn, _params), do: send_resp(conn, 404, "")

  def robots(conn, _params) do
    sitemap =
      if conn.assigns[:blog], do: "\nSitemap: #{absolute_url(conn, ~p"/sitemap.xml")}\n", else: ""

    conn
    |> cache_publicly()
    |> text("User-agent: *\nDisallow: /admin\nDisallow: /search\nDisallow: /users/\n" <> sitemap)
  end

  defp sitemap_entry({url, updated_at}) do
    lastmod = if updated_at, do: "<lastmod>#{DateTime.to_iso8601(updated_at)}</lastmod>", else: ""
    "  <url><loc>#{xml_escape(url)}</loc>#{lastmod}</url>\n"
  end

  defp put_blog_assign(conn, _opts), do: maybe_set_blog(conn)
end
