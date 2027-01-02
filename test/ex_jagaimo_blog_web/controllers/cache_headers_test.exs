defmodule ExJagaimoBlogWeb.CacheHeadersTest do
  use ExJagaimoBlogWeb.ConnCase

  setup %{conn: conn} do
    insert(:blog, host: "foo.com")
    %{conn: %{conn | host: "foo.com"}}
  end

  for path <- ~w(/robots.txt /sitemap.xml /manifest.webmanifest) do
    test "#{path} can be cached for an hour and sets no cookies", %{conn: conn} do
      conn = get(conn, unquote(path))

      assert conn.status == 200
      assert get_resp_header(conn, "cache-control") == ["public, max-age=3600"]
      assert get_resp_header(conn, "set-cookie") == []
    end
  end

  test "a host with no blog isn't cached", %{conn: conn} do
    for path <- ~w(/robots.txt /sitemap.xml) do
      conn = get(%{conn | host: "unknown.example"}, path)
      assert get_resp_header(conn, "cache-control") == ["max-age=0, private, must-revalidate"]
    end
  end

  test "static files without a version in their address can be cached for a day", %{conn: conn} do
    conn = get(conn, "/favicon.ico")

    assert conn.status == 200
    assert get_resp_header(conn, "cache-control") == ["public, max-age=86400"]
  end

  # The feed is included because the WebSub hub fetches it right after a post
  # is published, and mustn't be given an old copy.
  test "pages and the feed are always checked for changes", %{conn: conn} do
    for path <- ~w(/ /feed.atom /users/log-in) do
      assert get_resp_header(get(conn, path), "cache-control") ==
               ["max-age=0, private, must-revalidate"]
    end
  end
end
