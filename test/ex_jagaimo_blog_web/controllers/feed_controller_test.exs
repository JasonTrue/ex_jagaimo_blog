defmodule ExJagaimoBlogWeb.FeedControllerTest do
  use ExJagaimoBlogWeb.ConnCase

  describe "feed without a matching blog" do
    test "renders an empty feed when there are no posts", %{conn: conn} do
      conn = get(conn, Routes.atom_feed_path(conn, :feed))

      assert response_content_type(conn, :atom) =~ "application/atom+xml"
      body = response(conn, 200)
      assert body =~ "<title>Posts</title>"
      refute body =~ "<entry>"
    end

    test "lists posts across every blog", %{conn: conn} do
      post = insert(:post, title: "Hello & <World>")

      conn = get(conn, Routes.atom_feed_path(conn, :feed))
      body = response(conn, 200)

      assert body =~ "<title>Hello &amp; &lt;World&gt;</title>"
      assert body =~ post.slug
      assert body =~ post.user.name
    end
  end

  describe "feed scoped to a blog by host" do
    test "uses the blog's name and subheading, and only its posts", %{conn: conn} do
      blog = insert(:blog, host: "blog.example.com", subheading: "A subheading")
      other_blog = insert(:blog, host: "other.example.com")
      post = insert(:post, blog: blog, title: "On this blog")
      insert(:post, blog: other_blog, title: "On the other blog")

      conn = %{conn | host: "blog.example.com"}
      conn = get(conn, Routes.atom_feed_path(conn, :feed))
      body = response(conn, 200)

      assert body =~ "<title>#{blog.name}</title>"
      assert body =~ "<subtitle>A subheading</subtitle>"
      assert body =~ "<title>On this blog</title>"
      refute body =~ "On the other blog"
      assert body =~ "http://blog.example.com/archive/"
      assert body =~ post.slug
    end
  end

  test "escapes HTML in the story as text content", %{conn: conn} do
    insert(:post, story: "<script>alert(1)</script>")

    conn = get(conn, Routes.atom_feed_path(conn, :feed))
    body = response(conn, 200)

    assert body =~ "&lt;script&gt;alert(1)&lt;/script&gt;"
    refute body =~ "<script>"
  end
end
