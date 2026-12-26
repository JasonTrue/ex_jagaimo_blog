defmodule ExJagaimoBlogWeb.PostControllerTest do
  use ExJagaimoBlogWeb.ConnCase

  #  alias ExJagaimoBlog.Posts

  describe "index" do
    test "with no blog, and no posts, show an empty posts list", %{conn: conn} do
      conn = get(conn, ~p"/posts")
      assert html_response(conn, 200) =~ "<title>Posts</title>"
    end
  end

  describe "show" do
    test "with a blog which has a slug, find and show the page by slug", %{conn: conn} do
      post = insert(:post, alternate_id: nil)

      conn = get(conn, ~p"/posts/#{post.slug}")

      assert html_response(conn, 200) =~ "<title>#{post.title}</title>"
      assert html_response(conn, 200) =~ post.story
    end
  end

  #
  #  describe "new post" do
  #    test "renders form", %{conn: conn} do
  #      conn = get(conn, ~p"/posts/new")
  #      assert html_response(conn, 200) =~ "New Post"
  #    end
  #  end
  #
  #  describe "create post" do
  #    test "redirects to show when data is valid", %{conn: conn} do
  #      conn = post(conn, ~p"/posts", post: @create_attrs)
  #
  #      assert %{id: id} = redirected_params(conn)
  #      assert redirected_to(conn) == ~p"/posts/#{id}"
  #
  #      conn = get(conn, ~p"/posts/#{id}")
  #      assert html_response(conn, 200) =~ "Show Post"
  #    end
  #
  #    test "renders errors when data is invalid", %{conn: conn} do
  #      conn = post(conn, ~p"/posts", post: @invalid_attrs)
  #      assert html_response(conn, 200) =~ "New Post"
  #    end
  #  end
  #
  #  describe "edit post" do
  #    setup [:create_post]
  #
  #    test "renders form for editing chosen post", %{conn: conn, post: post} do
  #      conn = get(conn, ~p"/posts/#{post}/edit")
  #      assert html_response(conn, 200) =~ "Edit Post"
  #    end
  #  end
  #
  #  describe "update post" do
  #    setup [:create_post]
  #
  #    test "redirects when data is valid", %{conn: conn, post: post} do
  #      conn = put(conn, ~p"/posts/#{post}", post: @update_attrs)
  #      assert redirected_to(conn) == ~p"/posts/#{post}"
  #
  #      conn = get(conn, ~p"/posts/#{post}")
  #      assert html_response(conn, 200)
  #    end
  #
  #    test "renders errors when data is invalid", %{conn: conn, post: post} do
  #      conn = put(conn, ~p"/posts/#{post}", post: @invalid_attrs)
  #      assert html_response(conn, 200) =~ "Edit Post"
  #    end
  #  end
  #
  #  describe "delete post" do
  #    setup [:create_post]
  #
  #    test "deletes chosen post", %{conn: conn, post: post} do
  #      conn = delete(conn, ~p"/posts/#{post}")
  #      assert redirected_to(conn) == ~p"/posts"
  #      assert_error_sent 404, fn ->
  #        get(conn, ~p"/posts/#{post}")
  #      end
  #    end
  #  end
  #
  #  defp create_post(_) do
  #    post = fixture(:post)
  #    %{post: post}
  #  end
end
