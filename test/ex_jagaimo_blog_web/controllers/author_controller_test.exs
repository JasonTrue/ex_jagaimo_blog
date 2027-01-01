defmodule ExJagaimoBlogWeb.AuthorControllerTest do
  use ExJagaimoBlogWeb.ConnCase

  describe "GET /authors/:id" do
    test "shows the author's name", %{conn: conn} do
      blog = insert(:blog, host: "foo.com")
      author = insert(:user, name: "Jamie Author")
      insert(:authorship, user: author, blog: blog)
      insert(:post, blog: blog, user: author, title: "A post by Jamie")

      html =
        conn
        |> Map.put(:host, "foo.com")
        |> get(~p"/authors/#{author}")
        |> html_response(200)

      assert html =~ "Jamie Author"
    end

    test "titles the page About the author, and headers the post list", %{conn: conn} do
      blog = insert(:blog, host: "foo.com")
      author = insert(:user, name: "Jamie Author")
      insert(:authorship, user: author, blog: blog)
      insert(:post, blog: blog, user: author, title: "A post by Jamie")

      html =
        conn
        |> Map.put(:host, "foo.com")
        |> get(~p"/authors/#{author}")
        |> html_response(200)

      assert html =~ "About Jamie Author"
      assert html =~ "Recent posts by Jamie Author"
    end

    test "lists this author's posts on the current blog", %{conn: conn} do
      blog = insert(:blog, host: "foo.com")
      author = insert(:user)
      insert(:authorship, user: author, blog: blog)
      post = insert(:post, blog: blog, user: author, title: "Written by our author")

      html =
        conn
        |> Map.put(:host, "foo.com")
        |> get(~p"/authors/#{author}")
        |> html_response(200)

      assert html =~ post.title
    end

    test "omits this author's own draft posts (they have no publish_at to link to)", %{
      conn: conn
    } do
      blog = insert(:blog, host: "foo.com")
      author = insert(:user)
      insert(:authorship, user: author, blog: blog)

      published = insert(:post, blog: blog, user: author, title: "A published post")

      insert(:post,
        blog: blog,
        user: author,
        status: "draft",
        publish_at: nil,
        title: "A draft post"
      )

      html =
        conn
        |> Map.put(:host, "foo.com")
        |> get(~p"/authors/#{author}")
        |> html_response(200)

      assert html =~ published.title
      refute html =~ "A draft post"
    end

    test "omits posts by other authors", %{conn: conn} do
      blog = insert(:blog, host: "foo.com")
      author = insert(:user)
      other_author = insert(:user)
      insert(:authorship, user: author, blog: blog)
      insert(:post, blog: blog, user: author, title: "Written by our author")
      other_post = insert(:post, blog: blog, user: other_author, title: "Someone else's post")

      html =
        conn
        |> Map.put(:host, "foo.com")
        |> get(~p"/authors/#{author}")
        |> html_response(200)

      refute html =~ other_post.title
    end

    test "omits this author's posts on a different blog", %{conn: conn} do
      blog = insert(:blog, host: "foo.com")
      other_blog = insert(:blog, host: "bar.com")
      author = insert(:user)
      insert(:authorship, user: author, blog: blog)
      insert(:post, blog: other_blog, user: author, title: "Posted on the other blog")

      html =
        conn
        |> Map.put(:host, "foo.com")
        |> get(~p"/authors/#{author}")
        |> html_response(200)

      refute html =~ "Posted on the other blog"
    end

    test "redirects to /blogs when no blog matches the current host", %{conn: conn} do
      author = insert(:user)

      conn =
        conn
        |> Map.put(:host, "no-blog-matches-this.example.com")
        |> get(~p"/authors/#{author}")

      assert redirected_to(conn) == ~p"/blogs"
    end

    test "shows the author's biography when present", %{conn: conn} do
      blog = insert(:blog, host: "foo.com")
      author = insert(:user, bio: "<p>I like soup.</p>")
      insert(:authorship, user: author, blog: blog)
      insert(:post, blog: blog, user: author)

      html =
        conn
        |> Map.put(:host, "foo.com")
        |> get(~p"/authors/#{author}")
        |> html_response(200)

      assert html =~ "data-author-bio"
      assert html =~ "I like soup."
    end

    test "omits the biography section when the author has no bio", %{conn: conn} do
      blog = insert(:blog, host: "foo.com")
      author = insert(:user, bio: nil)
      insert(:authorship, user: author, blog: blog)
      insert(:post, blog: blog, user: author)

      html =
        conn
        |> Map.put(:host, "foo.com")
        |> get(~p"/authors/#{author}")
        |> html_response(200)

      refute html =~ "data-author-bio"
    end

    test "404s when the author doesn't exist", %{conn: conn} do
      insert(:blog, host: "foo.com")

      conn = conn |> Map.put(:host, "foo.com")

      assert_error_sent 404, fn ->
        get(conn, ~p"/authors/999999999")
      end
    end

    test "404s when the user has no authorship for this blog", %{conn: conn} do
      insert(:blog, host: "foo.com")
      user = insert(:user)

      conn = conn |> Map.put(:host, "foo.com")

      assert_error_sent 404, fn ->
        get(conn, ~p"/authors/#{user}")
      end
    end

    test "404s when the user has an authorship, but for a different blog", %{conn: conn} do
      insert(:blog, host: "foo.com")
      other_blog = insert(:blog, host: "bar.com")
      user = insert(:user)
      insert(:authorship, user: user, blog: other_blog)

      conn = conn |> Map.put(:host, "foo.com")

      assert_error_sent 404, fn ->
        get(conn, ~p"/authors/#{user}")
      end
    end

    test "renders an og:type=profile social card", %{conn: conn} do
      blog = insert(:blog, host: "foo.com")
      author = insert(:user, name: "Jamie Author")
      insert(:authorship, user: author, blog: blog)

      html =
        conn
        |> Map.put(:host, "foo.com")
        |> get(~p"/authors/#{author}")
        |> html_response(200)

      assert html =~ ~s(<meta property="og:type" content="profile">)
      assert html =~ ~s(<meta property="og:title" content="Jamie Author">)
    end
  end
end
