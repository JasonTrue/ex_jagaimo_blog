defmodule ExJagaimoBlogWeb.Plugs.LegacyAspxRedirectTest do
  use ExJagaimoBlogWeb.ConnCase

  test "GET /*.aspx redirects permanently to the same path without the extension", %{
    conn: conn
  } do
    conn = get(conn, "/2010/11/welcome-to-the-world.aspx")

    assert redirected_to(conn, 301) == "/2010/11/welcome-to-the-world"
  end

  test "GET /*.aspx matches the extension case-insensitively", %{conn: conn} do
    conn = get(conn, "/default.ASPX")

    assert redirected_to(conn, 301) == "/default"
  end

  test "GET /*.aspx preserves the query string", %{conn: conn} do
    conn = get(conn, "/page.aspx?foo=bar")

    assert redirected_to(conn, 301) == "/page?foo=bar"
  end

  test "GET /*.aspx re-encodes special characters in the path", %{conn: conn} do
    conn = get(conn, "/some%20post.aspx")

    assert redirected_to(conn, 301) == "/some%20post"
  end

  test "GET on an unmatched path that isn't .aspx still 404s", %{conn: conn} do
    conn = get(conn, "/totally/bogus/path")

    assert html_response(conn, 404) =~ "Page not found"
  end

  test "GET on a .aspx path that collides with a more specific route still redirects", %{
    conn: conn
  } do
    # /archive/:year/:month/:day/:id structurally matches this path too
    # (with id bound to "2697.aspx"), so the redirect has to win before
    # the router ever gets a chance to dispatch to that route.
    conn = get(conn, "/archive/2006/10/03/2697.aspx")

    assert redirected_to(conn, 301) == "/archive/2006/10/03/2697"
  end
end
