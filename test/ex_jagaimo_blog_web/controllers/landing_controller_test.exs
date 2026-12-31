defmodule ExJagaimoBlogWeb.LandingControllerTest do
  use ExJagaimoBlogWeb.ConnCase

  test "Host set GET /", %{conn: conn} do
    insert(:blog, host: "foo.com")

    conn =
      conn
      |> Map.put(:host, "foo.com")
      |> get("/")

    assert html_response(conn, 200)
  end

  test "the page advertises its atom feed for discovery", %{conn: conn} do
    insert(:blog, host: "foo.com")

    conn =
      conn
      |> Map.put(:host, "foo.com")
      |> get("/")

    assert html_response(conn, 200) =~
             ~s(<link rel="alternate" type="application/atom+xml")
  end

  test "No host set GET /", %{conn: conn} do
    conn =
      conn
      |> get("/")

    assert redirected_to(conn) =~ ~p"/blogs"
  end

  test "links to the Privacy Policy and Cookie Policy pages", %{conn: conn} do
    insert(:blog, host: "foo.com")

    html =
      conn
      |> Map.put(:host, "foo.com")
      |> get("/")
      |> html_response(200)

    assert html =~ ~s(href="/privacy-policy")
    assert html =~ ~s(href="/cookie-policy")
  end
end
