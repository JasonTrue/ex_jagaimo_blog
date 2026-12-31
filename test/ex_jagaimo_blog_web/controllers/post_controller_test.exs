defmodule ExJagaimoBlogWeb.PostControllerTest do
  use ExJagaimoBlogWeb.ConnCase

  #  alias ExJagaimoBlog.Posts

  describe "index" do
    test "with no blog, and no posts, show an empty posts list", %{conn: conn} do
      conn = get(conn, ~p"/posts")
      assert html_response(conn, 200) =~ "<title>Posts</title>"
    end

    test "the plain archive page's feed discovery link points at its own atom feed", %{
      conn: conn
    } do
      conn = get(conn, ~p"/archive")

      assert html_response(conn, 200) =~
               ~s(<link rel="alternate" type="application/atom+xml" title="Posts" href="http://www.example.com/archive?_format=atom">)
    end

    test "a year-filtered archive page's feed discovery link includes the year filter", %{
      conn: conn
    } do
      conn = get(conn, ~p"/archive/2010")

      assert html_response(conn, 200) =~
               ~s(href="http://www.example.com/archive/2010?_format=atom")
    end

    test "a tag-filtered archive page's feed discovery link includes the tag filter", %{
      conn: conn
    } do
      conn = get(conn, "/archive/tags/Food")

      assert html_response(conn, 200) =~
               ~s(href="http://www.example.com/archive/tags/Food?_format=atom")
    end

    test "a non-archive page keeps the generic site-wide feed discovery link", %{conn: conn} do
      post = insert(:post, alternate_id: nil)

      conn = get(conn, ~p"/posts/#{post.slug}")

      assert html_response(conn, 200) =~
               ~s(<link rel="alternate" type="application/atom+xml" title="#{post.title}" href="/feed.atom">)
    end

    test "each post links its author's name to the author's page", %{conn: conn} do
      post = insert(:post, alternate_id: nil)

      conn = get(conn, ~p"/archive")

      html = html_response(conn, 200)
      assert html =~ ~s(href="/authors/#{post.user.id}")
      assert html =~ Phoenix.HTML.safe_to_string(Phoenix.HTML.html_escape(post.user.name))
    end
  end

  describe "archive atom feed" do
    test "GET /archive?_format=atom returns an atom feed of all posts", %{conn: conn} do
      post = insert(:post, alternate_id: nil)

      conn = get(conn, ~p"/archive?_format=atom")

      assert response_content_type(conn, :atom) =~ "application/atom+xml"
      body = response(conn, 200)
      assert body =~ "<title>#{post.title}</title>"
    end

    test "GET /archive/:year?_format=atom only includes posts from that year", %{conn: conn} do
      matching = insert(:post, alternate_id: nil, publish_at: ~U[2010-06-01 12:00:00Z])
      other = insert(:post, alternate_id: nil, publish_at: ~U[2015-06-01 12:00:00Z])

      conn = get(conn, ~p"/archive/2010?_format=atom")
      body = response(conn, 200)

      assert body =~ matching.title
      refute body =~ other.title
    end

    test "GET /archive/tags/:tag?_format=atom only includes posts with that tag", %{conn: conn} do
      tagged = insert(:post, alternate_id: nil)
      {:ok, tagged} = ExJagaimoBlog.Blogs.update_post(tagged, %{"tags" => "Food"})
      untagged = insert(:post, alternate_id: nil)

      conn = get(conn, "/archive/tags/Food?_format=atom")
      body = response(conn, 200)

      assert body =~ tagged.title
      refute body =~ untagged.title
    end

    test "the self link forces _format=atom and the alternate link drops it", %{conn: conn} do
      insert(:post, alternate_id: nil)

      conn = get(conn, ~p"/archive?_format=atom")
      body = response(conn, 200)

      assert body =~ ~s(href="http://www.example.com/archive?_format=atom" rel="self")
      assert body =~ ~s(href="http://www.example.com/archive" rel="alternate")
    end

    test "content negotiation via an Accept header works without the _format param", %{
      conn: conn
    } do
      insert(:post, alternate_id: nil)

      conn =
        conn
        |> put_req_header("accept", "application/atom+xml")
        |> get(~p"/archive")

      assert response_content_type(conn, :atom) =~ "application/atom+xml"
    end

    test "GET /archive.atom also returns an atom feed, with no path params at all", %{
      conn: conn
    } do
      post = insert(:post, alternate_id: nil)

      conn = get(conn, "/archive.atom")

      assert response_content_type(conn, :atom) =~ "application/atom+xml"
      body = response(conn, 200)
      assert body =~ post.title
      assert body =~ ~s(href="http://www.example.com/archive.atom" rel="self")
      assert body =~ ~s(href="http://www.example.com/archive" rel="alternate")
    end

    test "a .atom path extension filters by year just like the html page does", %{conn: conn} do
      matching = insert(:post, alternate_id: nil, publish_at: ~U[2010-06-01 12:00:00Z])
      other = insert(:post, alternate_id: nil, publish_at: ~U[2015-06-01 12:00:00Z])

      conn = get(conn, "/archive/2010.atom")
      body = response(conn, 200)

      assert response_content_type(conn, :atom) =~ "application/atom+xml"
      assert body =~ matching.title
      refute body =~ other.title
      assert body =~ ~s(href="http://www.example.com/archive/2010.atom" rel="self")
      assert body =~ ~s(href="http://www.example.com/archive/2010" rel="alternate")
    end

    test "a .atom path extension filters by tag just like the html page does", %{conn: conn} do
      tagged = insert(:post, alternate_id: nil)
      {:ok, tagged} = ExJagaimoBlog.Blogs.update_post(tagged, %{"tags" => "Food"})
      untagged = insert(:post, alternate_id: nil)

      conn = get(conn, "/archive/tags/Food.atom")
      body = response(conn, 200)

      assert body =~ tagged.title
      refute body =~ untagged.title
      assert body =~ ~s(href="http://www.example.com/archive/tags/Food.atom" rel="self")
      assert body =~ ~s(href="http://www.example.com/archive/tags/Food" rel="alternate")
    end

    test "a .atom path extension on the last of several tag segments still filters correctly",
         %{conn: conn} do
      both = insert(:post, alternate_id: nil)
      {:ok, both} = ExJagaimoBlog.Blogs.update_post(both, %{"tags" => "Food, Dessert"})
      food_only = insert(:post, alternate_id: nil)
      {:ok, food_only} = ExJagaimoBlog.Blogs.update_post(food_only, %{"tags" => "Food"})

      conn = get(conn, "/archive/tags/Food/Dessert.atom")
      body = response(conn, 200)

      assert body =~ both.title
      refute body =~ food_only.title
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

    test "links the author's name to the author's page", %{conn: conn} do
      post = insert(:post, alternate_id: nil)

      conn = get(conn, ~p"/posts/#{post.slug}")

      html = html_response(conn, 200)
      assert html =~ ~s(href="/authors/#{post.user.id}")
      assert html =~ Phoenix.HTML.safe_to_string(Phoenix.HTML.html_escape(post.user.name))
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

    test "the new post page offers an image upload scoped by a draft token", %{
      conn: conn,
      blog: blog
    } do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      conn = conn |> log_in_user(user)

      html = html_response(get(conn, ~p"/posts/new"), 200)

      assert html =~ "image-upload"
      assert [[_match, draft_token]] = Regex.scan(~r/name="draft_token" value="([^"]+)"/, html)
      assert {:ok, _} = Ecto.UUID.cast(draft_token)
    end

    test "a failed post creation re-renders the new page with the same draft token", %{
      conn: conn,
      blog: blog
    } do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      conn = conn |> log_in_user(user)

      submitted_token = Ecto.UUID.generate()

      create_conn =
        post(conn, ~p"/posts", %{
          "draft_token" => submitted_token,
          "post" => %{"title" => "", "story" => ""}
        })

      html = html_response(create_conn, 200)
      assert html =~ ~s(name="draft_token" value="#{submitted_token}")
    end

    test "saving a new post enqueues deleting draft-scoped images it never used", %{
      conn: conn,
      blog: blog
    } do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      conn = conn |> log_in_user(user)

      draft_token = Ecto.UUID.generate()

      {:ok, kept} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          draft_token: draft_token
        })

      {:ok, removed} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          draft_token: draft_token
        })

      story = "<img src=\"#{ExJagaimoBlog.Images.public_url(kept, blog)}\">"

      create_conn =
        post(conn, ~p"/posts", %{
          "draft_token" => draft_token,
          "post" => %{"title" => "A post with one image", "story" => story}
        })

      assert redirected_to(create_conn) =~ "/posts/"

      assert_enqueued(
        worker: ExJagaimoBlog.Images.DeleteImageWorker,
        args: %{image_id: removed.id}
      )

      refute_enqueued(
        worker: ExJagaimoBlog.Images.DeleteImageWorker,
        args: %{image_id: kept.id}
      )
    end

    test "saving a new post reassigns its draft-scoped images to the new post", %{
      conn: conn,
      blog: blog
    } do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      conn = conn |> log_in_user(user)

      draft_token = Ecto.UUID.generate()

      {:ok, image} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          draft_token: draft_token
        })

      story = "<img src=\"#{ExJagaimoBlog.Images.public_url(image, blog)}\">"

      create_conn =
        post(conn, ~p"/posts", %{
          "draft_token" => draft_token,
          "post" => %{"title" => "A post with one image", "story" => story}
        })

      assert redirected_to(create_conn) =~ "/posts/"

      post = ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, title: "A post with one image")

      assert %{post_id: post_id, draft_token: nil} =
               ExJagaimoBlog.Repo.get!(ExJagaimoBlog.Images.Image, image.id)

      assert post_id == post.id
    end
  end

  describe "edit post" do
    setup %{conn: conn} do
      blog = insert(:blog)
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      post = insert(:post, blog: blog, user: user)

      %{conn: conn |> Map.put(:host, blog.host) |> log_in_user(user), blog: blog, post: post}
    end

    test "sets a page title naming the post", %{conn: conn, post: post} do
      conn = get(conn, ~p"/posts/#{post}/edit")
      assert html_response(conn, 200) =~ "<title>Edit post: #{post.title}</title>"
    end

    test "keeps the page title naming the post when the update is invalid", %{
      conn: conn,
      post: post
    } do
      conn = put(conn, ~p"/posts/#{post}", post: %{"title" => ""})
      assert html_response(conn, 200) =~ "<title>Edit post: #{post.title}</title>"
    end

    test "saving a story with an image removed enqueues deleting it from the provider", %{
      conn: conn,
      blog: blog,
      post: post
    } do
      user = post.user

      {:ok, kept} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          post_id: post.id
        })

      {:ok, removed} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          post_id: post.id
        })

      new_story = "<p>hello</p><img src=\"#{ExJagaimoBlog.Images.public_url(kept, blog)}\">"

      conn = put(conn, ~p"/posts/#{post}", post: %{"story" => new_story})
      assert redirected_to(conn) == ~p"/posts/#{post}"

      assert_enqueued(
        worker: ExJagaimoBlog.Images.DeleteImageWorker,
        args: %{image_id: removed.id}
      )

      refute_enqueued(
        worker: ExJagaimoBlog.Images.DeleteImageWorker,
        args: %{image_id: kept.id}
      )
    end

    test "offers an image upload scoped by the post's own id, not a draft token", %{
      conn: conn,
      post: post
    } do
      html = html_response(get(conn, ~p"/posts/#{post}/edit"), 200)

      assert html =~ "image-upload"
      refute html =~ "draft_token"
    end
  end

  describe "readonly mode" do
    setup %{conn: conn} do
      blog = insert(:blog)
      on_exit(fn -> ExJagaimoBlog.Readonly.reset!() end)
      %{conn: Map.put(conn, :host, blog.host), blog: blog}
    end

    test "rejects creating a post while readonly mode is active", %{conn: conn, blog: blog} do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      conn = conn |> log_in_user(user)

      ExJagaimoBlog.Readonly.enable()

      conn =
        post(conn, ~p"/posts", %{
          "post" => %{"title" => "A readonly-blocked post", "story" => "<p>hello</p>"}
        })

      assert redirected_to(conn) == ~p"/posts"
      refute ExJagaimoBlog.Repo.get_by(ExJagaimoBlog.Blogs.Post, title: "A readonly-blocked post")
    end
  end
end
