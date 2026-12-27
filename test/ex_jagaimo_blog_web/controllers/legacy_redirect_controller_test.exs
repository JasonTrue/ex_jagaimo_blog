defmodule ExJagaimoBlogWeb.LegacyRedirectControllerTest do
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
end
