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

    test "hides the Tagged footer when the post has no tags", %{conn: conn} do
      post = insert(:post, alternate_id: nil)

      conn = get(conn, ~p"/posts/#{post.slug}")

      refute html_response(conn, 200) =~ "Tagged"
    end

    test "shows the Tagged footer and its tags when the post has tags", %{conn: conn} do
      post = insert(:post, alternate_id: nil)
      {:ok, post} = ExJagaimoBlog.Blogs.update_post(post, %{"tags" => "Food"})

      conn = get(conn, ~p"/posts/#{post.slug}")

      assert html_response(conn, 200) =~ "Tagged"
      assert html_response(conn, 200) =~ "Food"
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

  describe "write access" do
    setup %{conn: conn} do
      blog = insert(:blog)
      %{conn: Map.put(conn, :host, blog.host), blog: blog}
    end

    test "anonymous visitors are redirected to log in", %{conn: conn} do
      conn = get(conn, ~p"/posts/new")
      assert redirected_to(conn) == ~p"/users/log-in"
    end

    test "a logged-in user without an authorship for the blog gets a 403", %{conn: conn} do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      conn = conn |> log_in_user(user) |> get(~p"/posts/new")
      assert conn.status == 403
    end

    test "a logged-in user with an authorship for the blog can create a post", %{
      conn: conn,
      blog: blog
    } do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)

      conn = conn |> log_in_user(user)

      assert html_response(get(conn, ~p"/posts/new"), 200) =~ "data-tiptap-editor"

      create_conn =
        post(conn, ~p"/posts", %{
          "post" => %{
            "title" => "A post",
            "story" => "<p>hello</p>",
            # An attempt to attribute the post to a different user is
            # ignored; the server always derives user_id from the session.
            "user_id" => to_string(insert(:user).id)
          }
        })

      assert redirected_to(create_conn) =~ "/posts/"

      post = ExJagaimoBlog.Blogs.Post |> ExJagaimoBlog.Repo.get_by!(title: "A post")
      assert post.user_id == user.id
      assert post.blog_id == blog.id
    end
  end
end
