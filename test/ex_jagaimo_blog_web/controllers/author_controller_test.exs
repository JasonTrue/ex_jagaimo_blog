defmodule ExJagaimoBlogWeb.AuthorControllerTest do
  use ExJagaimoBlogWeb.ConnCase

  describe "GET /authors/:id" do
    test "shows the author's name", %{conn: conn} do
      blog = insert(:blog, host: "foo.com")
      author = insert(:user, name: "Jamie Author")
      insert(:post, blog: blog, user: author, title: "A post by Jamie")

      html =
        conn
        |> Map.put(:host, "foo.com")
        |> get(~p"/authors/#{author}")
        |> html_response(200)

      assert html =~ "Jamie Author"
    end

    test "lists this author's posts on the current blog", %{conn: conn} do
      blog = insert(:blog, host: "foo.com")
      author = insert(:user)
      post = insert(:post, blog: blog, user: author, title: "Written by our author")

      html =
        conn
        |> Map.put(:host, "foo.com")
        |> get(~p"/authors/#{author}")
        |> html_response(200)

      assert html =~ post.title
    end

    test "omits posts by other authors", %{conn: conn} do
      blog = insert(:blog, host: "foo.com")
      author = insert(:user)
      other_author = insert(:user)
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
      insert(:blog, host: "foo.com")
      other_blog = insert(:blog, host: "bar.com")
      author = insert(:user)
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

    test "404s when the author doesn't exist", %{conn: conn} do
      insert(:blog, host: "foo.com")

      conn = conn |> Map.put(:host, "foo.com")

      assert_error_sent 404, fn ->
        get(conn, ~p"/authors/999999999")
      end
    end
  end
end
