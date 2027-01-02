defmodule ExJagaimoBlogWeb.CacheHeaders do
  @moduledoc """
  Lets browsers and the CDN keep a response that's the same for every visitor.

  Everything else keeps Plug's default, which has browsers check for changes
  every time. Don't use this on a page that sets a cookie or contains a form:
  the CDN would give one visitor's copy to others. The Atom feeds aren't
  cached either, because the WebSub hub fetches them right after a post is
  published and would get an old copy.
  """
  import Plug.Conn

  alias ExJagaimoBlog.Blogs.Blog

  @doc "Caches the response for an hour, if the request is for a known blog."
  def cache_publicly(%{assigns: %{blog: %Blog{}}} = conn),
    do: put_resp_header(conn, "cache-control", "public, max-age=3600")

  def cache_publicly(conn), do: conn
end
