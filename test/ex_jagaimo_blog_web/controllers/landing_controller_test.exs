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

  test "links the top post's author name to the author's page", %{conn: conn} do
    blog = insert(:blog, host: "foo.com")
    post = insert(:post, blog: blog)

    html =
      conn
      |> Map.put(:host, "foo.com")
      |> get("/")
      |> html_response(200)

    assert html =~ ~s(href="/authors/#{post.user.id}")
    assert html =~ Phoenix.HTML.safe_to_string(Phoenix.HTML.html_escape(post.user.name))
  end

  test "links to each post by its permalink", %{conn: conn} do
    blog = insert(:blog, host: "foo.com")

    for day <- 1..3 do
      insert(:post,
        blog: blog,
        slug: "post-#{day}",
        publish_at: DateTime.new!(Date.new!(2010, 4, day), ~T[10:00:00])
      )
    end

    html = %{conn | host: "foo.com"} |> get("/") |> html_response(200)

    for day <- 1..3, do: assert(html =~ ~s(href="/archive/2010/4/#{day}/post-#{day}"))
    refute html =~ ~s(href="/posts/)
  end

  test "renders an og:type=website social card", %{conn: conn} do
    blog = insert(:blog, host: "foo.com", name: "My Blog")

    html =
      conn
      |> Map.put(:host, "foo.com")
      |> get("/")
      |> html_response(200)

    assert html =~ ~s(<meta property="og:type" content="website">)
    assert html =~ ~s(<meta property="og:title" content="#{blog.name}">)
  end
end
