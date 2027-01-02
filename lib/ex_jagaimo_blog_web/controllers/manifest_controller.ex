defmodule ExJagaimoBlogWeb.ManifestController do
  @moduledoc """
  Serves a per-blog web app manifest (`/manifest.webmanifest`), resolved
  by the request's Host header like every other blog-scoped page. This
  is what Android/Chrome read to build a home-screen icon when a visitor
  "adds to home screen" -- a bare `<link rel="icon">` isn't enough for
  that. See `ExJagaimoBlogWeb.Layouts.root/1`'s `<link rel="manifest">`.
  """
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.Images
  alias ExJagaimoBlogWeb.CommonViewHelpers

  import ExJagaimoBlogWeb.CacheHeaders
  import ExJagaimoBlogWeb.Helpers.BlogHelper

  plug :put_blog_assign

  @manifest_icon_sizes [192, 512]

  def show(conn, _params) do
    manifest = %{
      "name" => blog_name(conn.assigns[:blog]),
      "display" => "browser",
      "icons" => icons(conn)
    }

    conn
    |> cache_publicly()
    |> put_resp_content_type("application/manifest+json")
    |> send_resp(200, Jason.encode!(manifest))
  end

  defp put_blog_assign(conn, _opts), do: maybe_set_blog(conn)

  defp blog_name(%Blog{name: name}), do: name
  defp blog_name(nil), do: "JagaimoBlog"

  defp icons(conn) do
    case {conn.assigns[:blog], CommonViewHelpers.active_favicon_image(conn)} do
      {%Blog{} = blog, image} when not is_nil(image) ->
        Enum.flat_map(@manifest_icon_sizes, &icon_entry(image, blog, &1))

      _no_blog_or_favicon ->
        []
    end
  end

  defp icon_entry(image, blog, size) do
    case Images.variant_url(image, blog, size) do
      nil -> []
      url -> [%{"src" => url, "sizes" => "#{size}x#{size}", "type" => "image/png"}]
    end
  end
end
