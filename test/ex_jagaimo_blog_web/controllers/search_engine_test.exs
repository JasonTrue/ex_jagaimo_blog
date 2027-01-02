defmodule ExJagaimoBlogWeb.SearchEngineTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  setup %{conn: conn} do
    blog = insert(:blog, host: "blog.example.com", name: "Potato Blog")
    user = insert(:user, name: "Potato Fan")
    insert(:authorship, blog: blog, user: user)

    post =
      insert(:post,
        blog: blog,
        user: user,
        slug: "a-post",
        title: "Chips </script> & dips",
        story: "<p>Some text.</p>",
        publish_at: ~U[2010-04-27 10:00:00Z]
      )

    %{conn: %{conn | host: "blog.example.com"}, blog: blog, user: user, post: post}
  end

  @post_url "https://blog.example.com/archive/2010/4/27/a-post"

  defp canonical(conn, path) do
    conn
    |> get(path)
    |> html_response(200)
    |> Floki.parse_document!()
    |> Floki.attribute("link[rel=canonical]", "href")
  end

  describe "canonical links" do
    test "every address of a post points to its https permalink", %{conn: conn} do
      assert canonical(conn, "/posts/a-post") == [@post_url]
      assert canonical(conn, "/archive/2010/4/27/a-post") == [@post_url]
    end

    test "list pages keep their page number and nothing else", %{conn: conn} do
      assert canonical(conn, "/?utm_source=x") == ["https://blog.example.com/"]
      assert canonical(conn, "/archive?page=1&x=y") == ["https://blog.example.com/archive"]
      assert canonical(conn, "/archive?page=2") == ["https://blog.example.com/archive?page=2"]
      assert canonical(conn, "/posts") == ["https://blog.example.com/archive"]
    end

    test "og:url matches", %{conn: conn} do
      html = conn |> get("/posts/a-post") |> html_response(200) |> Floki.parse_document!()
      assert Floki.attribute(html, ~s(meta[property="og:url"]), "content") == [@post_url]
    end
  end

  test "posts have structured data", %{conn: conn, user: user} do
    html = conn |> get("/posts/a-post") |> html_response(200)
    refute html =~ "Chips </script>"

    [{"script", _, [json]}] =
      html |> Floki.parse_document!() |> Floki.find(~s(script[type="application/ld+json"]))

    data = Jason.decode!(json)
    assert data["@type"] == "BlogPosting"
    assert data["headline"] == "Chips </script> & dips"
    assert data["description"] == "Some text."
    assert data["url"] == @post_url
    assert data["datePublished"] == "2010-04-27T10:00:00Z"

    assert data["author"] == %{
             "@type" => "Person",
             "name" => "Potato Fan",
             "url" => "https://blog.example.com/authors/#{user.id}"
           }

    refute Map.has_key?(data, "image")
    refute conn |> get("/archive") |> html_response(200) =~ "ld+json"
  end

  describe "sitemap.xml" do
    test "lists the home page, published posts and their authors", ctx do
      insert(:post, blog: ctx.blog, user: ctx.user, slug: "a-draft", status: "draft")
      insert(:post, slug: "another-blogs-post")

      conn = get(ctx.conn, "/sitemap.xml")
      assert response_content_type(conn, :xml) =~ "xml"
      body = response(conn, 200)

      assert body =~ "<loc>https://blog.example.com/</loc>"
      assert body =~ "<loc>#{@post_url}</loc>"
      assert body =~ "<lastmod>#{DateTime.to_iso8601(ctx.post.updated_at)}</lastmod>"
      assert body =~ "<loc>https://blog.example.com/authors/#{ctx.user.id}</loc>"
      refute body =~ "a-draft"
      refute body =~ "another-blogs-post"
    end

    test "is not found on a host with no blog", %{conn: conn} do
      assert %{conn | host: "unknown.example.com"} |> get("/sitemap.xml") |> response(404)
    end
  end

  describe "robots.txt" do
    test "points to the blog's own sitemap", %{conn: conn} do
      body = conn |> get("/robots.txt") |> text_response(200)
      assert body =~ "User-agent: *"
      assert body =~ "Disallow: /admin"
      assert body =~ "Sitemap: https://blog.example.com/sitemap.xml"
      refute body =~ ~r/Disallow: \/\s/
    end

    test "has no sitemap on a host with no blog", %{conn: conn} do
      body = %{conn | host: "unknown.example.com"} |> get("/robots.txt") |> text_response(200)
      refute body =~ "Sitemap"
    end
  end

  test "feed links use https, but entry ids stay as readers know them", %{conn: conn} do
    for path <- ["/feed.atom", "/archive.atom"] do
      body = conn |> get(path) |> response(200)
      assert body =~ ~s(<link href="#{@post_url}")
      assert body =~ ~s(<link href="https://blog.example.com#{path}" rel="self")
      assert body =~ "<id>http://blog.example.com#{path}</id>"
      assert body =~ "<id>http://blog.example.com/archive/2010/4/27/a-post</id>"
    end
  end

  test "local development addresses keep their own scheme and port", %{conn: conn} do
    conn = %{conn | host: "blog.example.com.localtest.me", port: 4000}

    assert canonical(conn, "/posts/a-post") == [
             "http://blog.example.com.localtest.me:4000/archive/2010/4/27/a-post"
           ]
  end
end
