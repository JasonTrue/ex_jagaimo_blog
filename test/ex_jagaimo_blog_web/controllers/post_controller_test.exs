defmodule ExJagaimoBlogWeb.PostControllerTest do
  use ExJagaimoBlogWeb.ConnCase

  alias ExJagaimoBlogWeb.CommonViewHelpers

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
               ~s(<link rel="alternate" type="application/atom+xml" title="Posts" href="https://www.example.com/archive?_format=atom">)
    end

    test "a year-filtered archive page's feed discovery link includes the year filter", %{
      conn: conn
    } do
      conn = get(conn, ~p"/archive/2010")

      assert html_response(conn, 200) =~
               ~s(href="https://www.example.com/archive/2010?_format=atom")
    end

    test "a tag-filtered archive page's feed discovery link includes the tag filter", %{
      conn: conn
    } do
      conn = get(conn, "/archive/tags/Food")

      assert html_response(conn, 200) =~
               ~s(href="https://www.example.com/archive/tags/Food?_format=atom")
    end

    test "renders an og:type=website social card", %{conn: conn} do
      conn = get(conn, ~p"/archive")

      assert html_response(conn, 200) =~ ~s(<meta property="og:type" content="website">)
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

  describe "pagination" do
    test "pagination links preserve an active date filter", %{conn: conn} do
      for _ <- 1..11, do: insert(:post, alternate_id: nil, publish_at: ~U[2024-06-01 12:00:00Z])

      conn = get(conn, ~p"/archive?year=2024")

      html = html_response(conn, 200)
      assert html =~ ~s(href="/archive?page=2&amp;year=2024")
    end

    test "without a tag, the tags page shows every post", %{conn: conn} do
      blog = insert(:blog, host: "www.example.com")
      insert(:post, blog: blog, title: "Untagged potato")

      for path <- ["/archive/tags", "/archive/tags/", "/archive/tags?year=2024"] do
        assert conn |> get(path) |> html_response(200) =~ "Archive"
      end

      assert conn |> get("/archive/tags") |> html_response(200) =~ "Untagged potato"
    end

    test "pagination links still work for a tag-only filtered view", %{conn: conn} do
      for _ <- 1..11 do
        post = insert(:post, alternate_id: nil)
        ExJagaimoBlog.Blogs.update_post(post, %{"tags" => "Food"})
      end

      conn = get(conn, ~p"/archive/tags/Food")

      html = html_response(conn, 200)
      assert html =~ ~s(href="/archive/tags/Food?page=2")
    end

    test "pagination links preserve a combined tag and date filter", %{conn: conn} do
      for _ <- 1..11 do
        post = insert(:post, alternate_id: nil, publish_at: ~U[2024-06-01 12:00:00Z])
        ExJagaimoBlog.Blogs.update_post(post, %{"tags" => "Food"})
      end

      conn = get(conn, ~p"/archive/tags/Food?year=2024")

      html = html_response(conn, 200)
      assert html =~ ~s(href="/archive/tags/Food?page=2&amp;year=2024")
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

      assert body =~ ~s(href="https://www.example.com/archive?_format=atom" rel="self")
      assert body =~ ~s(href="https://www.example.com/archive" rel="alternate")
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
      assert body =~ ~s(href="https://www.example.com/archive.atom" rel="self")
      assert body =~ ~s(href="https://www.example.com/archive" rel="alternate")
    end

    test "a .atom path extension filters by year just like the html page does", %{conn: conn} do
      matching = insert(:post, alternate_id: nil, publish_at: ~U[2010-06-01 12:00:00Z])
      other = insert(:post, alternate_id: nil, publish_at: ~U[2015-06-01 12:00:00Z])

      conn = get(conn, "/archive/2010.atom")
      body = response(conn, 200)

      assert response_content_type(conn, :atom) =~ "application/atom+xml"
      assert body =~ matching.title
      refute body =~ other.title
      assert body =~ ~s(href="https://www.example.com/archive/2010.atom" rel="self")
      assert body =~ ~s(href="https://www.example.com/archive/2010" rel="alternate")
    end

    test "a .atom path extension filters by tag just like the html page does", %{conn: conn} do
      tagged = insert(:post, alternate_id: nil)
      {:ok, tagged} = ExJagaimoBlog.Blogs.update_post(tagged, %{"tags" => "Food"})
      untagged = insert(:post, alternate_id: nil)

      conn = get(conn, "/archive/tags/Food.atom")
      body = response(conn, 200)

      assert body =~ tagged.title
      refute body =~ untagged.title
      assert body =~ ~s(href="https://www.example.com/archive/tags/Food.atom" rel="self")
      assert body =~ ~s(href="https://www.example.com/archive/tags/Food" rel="alternate")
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

    test "links to the posts before and after it on the same blog", %{conn: conn} do
      blog = insert(:blog)
      at = &DateTime.new!(Date.new!(2010, 4, &1), ~T[10:00:00])
      insert(:post, blog: blog, slug: "older", title: "Older post", publish_at: at.(1))
      post = insert(:post, blog: blog, publish_at: at.(3))
      insert(:post, blog: blog, slug: "newer", title: "Newer post", publish_at: at.(5))

      nav =
        %{conn | host: blog.host}
        |> get(~p"/posts/#{post}")
        |> html_response(200)
        |> Floki.parse_document!()
        |> Floki.find("nav[data-post-neighbours]")

      assert Floki.attribute(nav, "a[rel=prev]", "href") == ["/archive/2010/4/1/older"]
      assert Floki.attribute(nav, "a[rel=next]", "href") == ["/archive/2010/4/5/newer"]
      assert Floki.text(nav) =~ "Older post"
      assert Floki.text(nav) =~ "Newer post"
    end

    test "a blog's only post has no previous or next links", %{conn: conn} do
      html = conn |> get(~p"/posts/#{insert(:post)}") |> html_response(200)
      refute html =~ "data-post-neighbours"
    end

    test "images after the first load only when they're scrolled to", %{conn: conn} do
      post = insert(:post, story: ~s(<p><img src="/1.jpg"> <img src="/2.jpg"></p>))
      html = conn |> get(~p"/posts/#{post}") |> html_response(200)

      assert html =~ ~s(<img src="/1.jpg"> <img loading="lazy" src="/2.jpg">)
    end

    test "renders an og:type=article social card", %{conn: conn} do
      post =
        insert(:post,
          alternate_id: nil,
          story: ~s(<p>Some story text.</p><img src="https://cdn.example.com/embedded.jpg">)
        )

      html = conn |> get(~p"/posts/#{post.slug}") |> html_response(200)

      assert html =~ ~s(<meta property="og:type" content="article">)
      assert html =~ ~s(<meta property="og:title" content="#{post.title}">)
      assert html =~ ~r{<meta property="article:author" content="[^"]*/authors/#{post.user.id}">}
      assert html =~ ~s(<meta property="og:image" content="https://cdn.example.com/embedded.jpg">)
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

    test "GET /posts/new creates a draft post and redirects to its edit page", %{
      conn: conn,
      blog: blog
    } do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      conn = conn |> log_in_user(user)

      new_conn = get(conn, ~p"/posts/new")

      assert %{status: "draft", title: nil, story: nil} =
               post = ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, blog_id: blog.id)

      assert post.user_id == user.id
      assert redirected_to(new_conn) == ~p"/posts/#{post}/edit"

      edit_html = conn |> get(redirected_to(new_conn)) |> html_response(200)
      assert edit_html =~ "data-tiptap-editor"
      assert edit_html =~ "image-upload"
    end

    test "a logged-in user with an authorship for the blog can draft and then publish a post", %{
      conn: conn,
      blog: blog
    } do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      conn = conn |> log_in_user(user)

      get(conn, ~p"/posts/new")
      post = ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, blog_id: blog.id)

      update_conn =
        put(conn, ~p"/posts/#{post}", %{
          "post" => %{
            "title" => "A post",
            "story" => "<p>hello</p>",
            # An attempt to attribute the post to a different user is
            # ignored; the server always derives user_id from the session.
            "user_id" => to_string(insert(:user).id)
          }
        })

      assert redirected_to(update_conn) =~ ~r"^/archive/\d+/\d+/\d+/a-post$"

      published = ExJagaimoBlog.Repo.get!(ExJagaimoBlog.Blogs.Post, post.id)
      assert published.user_id == user.id
      assert published.blog_id == blog.id
      assert published.status == "published"
    end

    test "PATCH /posts/:id/autosave persists partial content without requiring title/story", %{
      conn: conn,
      blog: blog
    } do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      conn = conn |> log_in_user(user)

      get(conn, ~p"/posts/new")
      post = ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, blog_id: blog.id)

      autosave_conn =
        patch(conn, ~p"/posts/#{post}/autosave", %{
          "post" => %{"title" => "A draft in progress", "story" => "<p>partial</p>"}
        })

      assert json_response(autosave_conn, 200) == %{"ok" => true}

      saved = ExJagaimoBlog.Repo.get!(ExJagaimoBlog.Blogs.Post, post.id)
      assert saved.title == "A draft in progress"
      assert saved.status == "draft"

      index_html = get(conn, ~p"/posts") |> html_response(200)
      refute index_html =~ "A draft in progress"
    end

    test "a user without an authorship for the blog gets a 403 autosaving someone else's post", %{
      conn: conn,
      blog: blog
    } do
      owner = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: owner, blog: blog)
      post = insert(:post, blog: blog, user: owner, status: "draft")

      outsider = ExJagaimoBlog.AccountsFixtures.user_fixture()
      conn = conn |> log_in_user(outsider)

      autosave_conn =
        patch(conn, ~p"/posts/#{post}/autosave", %{"post" => %{"title" => "hijacked"}})

      assert autosave_conn.status == 403
    end

    test "GET /posts/drafts lists only the current user's own drafts for their blog", %{
      conn: conn,
      blog: blog
    } do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      conn = conn |> log_in_user(user)

      mine = insert(:post, blog: blog, user: user, status: "draft", title: "My draft")
      insert(:post, blog: blog, user: user, status: "published", title: "My published post")
      insert(:post, blog: blog, user: insert(:user), status: "draft", title: "Someone else's")

      html = get(conn, ~p"/posts/drafts") |> html_response(200)

      assert html =~ mine.title
      refute html =~ "My published post"
      refute html =~ "Someone else's"
    end
  end

  describe "reading time and sharing" do
    setup %{conn: conn} do
      blog = insert(:blog, host: "blog.example.com")
      story = "<p>" <> String.duplicate("soup ", 700) <> "</p>"

      insert(:post,
        blog: blog,
        story: story,
        slug: "soup",
        publish_at: ~U[2010-04-27 10:00:00Z]
      )

      %{conn: %{conn | host: blog.host}, blog: blog}
    end

    test "a post shows how long it takes to read", %{conn: conn} do
      assert conn |> get("/archive/2010/4/27/soup") |> html_response(200) =~ "3 min read"
    end

    test "a post can be shared on common services, or by copying its link", %{conn: conn} do
      html = conn |> get("/archive/2010/4/27/soup") |> html_response(200)
      document = Floki.parse_document!(html)
      url = "https://blog.example.com/archive/2010/4/27/soup"

      assert [_] =
               Floki.find(
                 document,
                 "button[popovertarget^=share-dialog-]:not([popovertargetaction])"
               )

      links = Floki.find(document, "[id^=share-dialog-][popover] a")

      assert Enum.map(links, &(&1 |> Floki.text() |> String.trim())) ==
               ~w(Facebook X Bluesky Threads Mastodon LinkedIn Reddit WhatsApp LINE Email)

      assert length(Floki.find(links, "svg")) == 9

      for link <- links do
        [href] = Floki.attribute(link, "href")
        assert URI.decode_www_form(href) =~ url
      end

      for link <- links, [href] = Floki.attribute(link, "href"), not (href =~ "mailto:") do
        assert Floki.attribute(link, "target") == ["_blank"]
        assert Floki.attribute(link, "rel") == ["noopener nofollow"]
      end

      assert Floki.attribute(
               document,
               "[id^=share-dialog-][popover] button[data-copy]",
               "data-copy"
             ) == [url]
    end

    test "titles with symbols survive in share links", %{conn: conn} do
      insert(:post,
        blog: ExJagaimoBlog.Blogs.get_blog_by_host(conn.host),
        title: "Soup & 芋 #1?",
        slug: "symbols",
        publish_at: ~U[2010-04-28 10:00:00Z]
      )

      html = conn |> get("/archive/2010/4/28/symbols") |> html_response(200)

      [href] =
        html
        |> Floki.parse_document!()
        |> Floki.attribute("[id^=share-dialog-][popover] a[href*='x.com']", "href")

      assert %{"text" => "Soup & 芋 #1?"} = URI.decode_query(URI.parse(href).query)

      # Mail apps don't read "+" as a space.
      [mail] =
        html
        |> Floki.parse_document!()
        |> Floki.attribute("[id^=share-dialog-][popover] a[href^=mailto]", "href")

      assert mail =~ "subject=Soup%20%26%20"
    end

    test "a post lists related ones, and has no such section without any", ctx do
      path = "/archive/2010/4/27/soup"
      refute ctx.conn |> get(path) |> html_response(200) =~ "Related posts"

      stew =
        insert(:post,
          blog: ctx.blog,
          title: "Stew",
          slug: "stew",
          publish_at: ~U[2011-02-03 10:00:00Z]
        )

      soup = ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, slug: "soup")

      ExJagaimoBlog.Repo.insert_all("related_posts", [
        %{post_id: soup.id, related_post_id: stew.id, score: 0.5}
      ])

      document = ctx.conn |> get(path) |> html_response(200) |> Floki.parse_document!()
      section = Floki.find(document, "[data-related-posts]")
      assert Floki.attribute(section, "a", "href") == ["/archive/2011/2/3/stew"]
      assert Floki.text(section) =~ "Related posts"
      assert Floki.text(section) =~ "February 3, 2011"
    end

    test "every post shown in full has its own share dialog, with its canonical address", ctx do
      travel = insert(:tag, name: "Travel")
      insert(:post, blog: insert(:blog), title: "Elsewhere", tags: [travel])

      insert(:post,
        blog: ctx.blog,
        title: "Earliest",
        slug: "earliest",
        tags: [travel],
        publish_at: ~U[2009-01-01 10:00:00Z]
      )

      newest =
        insert(:post,
          blog: ctx.blog,
          title: "Newest",
          slug: "newest",
          tags: [insert(:tag, name: "Food"), travel],
          publish_at: ~U[2010-05-01 10:00:00Z]
        )

      soup = "https://blog.example.com/archive/2010/4/27/soup"
      newest_url = "https://blog.example.com/archive/2010/5/1/newest"
      earliest = "https://blog.example.com/archive/2009/1/1/earliest"

      for {path, urls} <- [
            {"/archive", [newest_url, soup, earliest]},
            {"/archive/tags/Food", [newest_url]},
            {"/", [newest_url]}
          ] do
        html = ctx.conn |> get(path) |> html_response(200)
        document = Floki.parse_document!(html)
        assert html =~ "min read"
        assert Floki.attribute(document, "button[data-copy]", "data-copy") == urls

        for id <- Floki.attribute(document, "button[popovertarget^=share-]", "popovertarget") do
          assert [dialog] = Floki.find(document, "##{id}")

          assert [_] =
                   Floki.find(
                     document,
                     Floki.attribute(dialog, "aria-labelledby") |> then(&"##{&1}")
                   )
        end
      end

      html = ctx.conn |> get("/archive/2010/5/1/newest") |> html_response(200)
      document = Floki.parse_document!(html)
      assert Floki.attribute(document, "link[rel=canonical]", "href") == [newest_url]
      assert Floki.attribute(document, "button[data-copy]", "data-copy") == [newest_url]
      assert document |> Floki.find("#share-dialog-#{newest.id}") |> Floki.text() =~ "Newest"
    end
  end

  describe "previewing a draft" do
    setup %{conn: conn} do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)
      draft = [blog: blog, user: user, status: "draft", publish_at: nil, slug: nil]
      conn = %{conn | host: blog.host}
      %{conn: log_in_user(conn, user), visitor: conn, blog: blog, draft: draft}
    end

    test "shows the author the saved draft, with a way back to editing", ctx do
      post = insert(:post, ctx.draft ++ [title: "Half done", story: "<p>So far.</p>"])
      html = ctx.conn |> get(~p"/posts/#{post}/preview") |> html_response(200)

      assert html =~ "Half done"
      assert html =~ "<p>So far.</p>"
      assert html =~ "Not published yet"
      assert html =~ ~s(href="/posts/#{post.id}/edit")
      refute html =~ "Unpublish"
    end

    test "works before the draft has a title or any text", ctx do
      post = insert(:post, ctx.draft ++ [title: nil, story: nil])
      html = ctx.conn |> get(~p"/posts/#{post}/preview") |> html_response(200)
      assert html =~ "(untitled draft)"
    end

    test "is only for the blog's authors", ctx do
      post = insert(:post, ctx.draft)
      outsider = ExJagaimoBlog.AccountsFixtures.user_fixture()

      assert ctx.visitor |> get(~p"/posts/#{post}/preview") |> redirected_to() ==
               ~p"/users/log-in"

      assert ctx.visitor
             |> log_in_user(outsider)
             |> get(~p"/posts/#{post}/preview")
             |> response(403)

      elsewhere = insert(:post, Keyword.put(ctx.draft, :blog, insert(:blog)))

      assert_error_sent 404, fn -> get(ctx.conn, ~p"/posts/#{elsewhere}/preview") end
    end

    test "a published post's preview is the post itself", ctx do
      post = insert(:post, blog: ctx.blog, publish_at: ~U[2010-04-27 10:00:00Z], slug: "live")

      assert ctx.conn |> get(~p"/posts/#{post}/preview") |> redirected_to() ==
               "/archive/2010/4/27/live"
    end

    test "is linked from the editor and the drafts list, but only for drafts", ctx do
      post = insert(:post, ctx.draft)
      live = insert(:post, blog: ctx.blog)
      link = ~s(href="/posts/#{post.id}/preview")

      assert ctx.conn |> get(~p"/posts/#{post}/edit") |> html_response(200) =~ link
      assert ctx.conn |> get(~p"/posts/drafts") |> html_response(200) =~ link
      refute ctx.conn |> get(~p"/posts/#{live}/edit") |> html_response(200) =~ "/preview"
    end
  end

  describe "a private link to a draft" do
    setup %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog, google_analytics: "G-TEST123")
      insert(:authorship, user: user, blog: blog)
      conn = %{conn | host: blog.host}

      draft =
        insert(:post,
          blog: blog,
          user: user,
          status: "draft",
          publish_at: nil,
          slug: nil,
          title: "Half done"
        )

      %{author: log_in_user(conn, user), visitor: conn, blog: blog, draft: draft}
    end

    defp share_path(ctx) do
      post(ctx.author, ~p"/posts/#{ctx.draft}/share")
      "/drafts/" <> ExJagaimoBlog.Repo.reload!(ctx.draft).share_token
    end

    test "lets someone without an account read it, until it's turned off", ctx do
      html = ctx.author |> get(~p"/posts/#{ctx.draft}/preview") |> html_response(200)
      refute html =~ "/drafts/"

      path = share_path(ctx)
      html = ctx.author |> get(~p"/posts/#{ctx.draft}/preview") |> html_response(200)
      assert html =~ path

      html = ctx.visitor |> get(path) |> html_response(200)
      assert html =~ "Half done"
      refute html =~ "/posts/#{ctx.draft.id}"

      delete(ctx.author, ~p"/posts/#{ctx.draft}/share")
      assert_error_sent 404, fn -> get(ctx.visitor, path) end
    end

    test "stays the same when asked for twice, and is new after being turned off", ctx do
      path = share_path(ctx)
      assert share_path(ctx) == path
      delete(ctx.author, ~p"/posts/#{ctx.draft}/share")
      refute share_path(ctx) == path
    end

    test "is kept from search engines, caches and analytics", ctx do
      conn =
        ctx.visitor |> put_req_cookie("cookie_consent", "accepted") |> get(share_path(ctx))

      assert get_resp_header(conn, "x-robots-tag") == ["noindex, nofollow"]
      assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]
      refute html_response(conn, 200) =~ "G-TEST123"
    end

    test "leads to the post once it's published, and ends if it's unpublished", ctx do
      path = share_path(ctx)
      draft = ExJagaimoBlog.Repo.reload!(ctx.draft)
      {:ok, post} = ExJagaimoBlog.Blogs.update_post(draft, %{"title" => "Done", "story" => "Hi"})
      assert ctx.visitor |> get(path) |> redirected_to() =~ ~r"^/archive/.*/done$"

      {:ok, _} = ExJagaimoBlog.Blogs.unpublish_post(post)
      assert_error_sent 404, fn -> get(ctx.visitor, path) end
    end

    test "works only on the draft's own blog", ctx do
      path = share_path(ctx)
      other = insert(:blog)
      assert_error_sent 404, fn -> get(%{ctx.visitor | host: other.host}, path) end
      assert_error_sent 404, fn -> get(%{ctx.visitor | host: "unknown.example"}, path) end
      assert_error_sent 404, fn -> get(ctx.visitor, "/drafts/guess") end
    end

    test "can only be made or ended by the blog's authors", ctx do
      outsider = log_in_user(ctx.visitor, insert(:user))

      for attempt <- [&post(&1, &2), &delete(&1, &2)] do
        path = ~p"/posts/#{ctx.draft}/share"
        assert ctx.visitor |> attempt.(path) |> redirected_to() == ~p"/users/log-in"
        assert outsider |> attempt.(path) |> response(403)
      end

      refute ExJagaimoBlog.Repo.reload!(ctx.draft).share_token
    end

    test "can't be set by autosaving, or made in read-only mode", ctx do
      patch(ctx.author, ~p"/posts/#{ctx.draft}/autosave", post: %{"share_token" => "guess"})
      on_exit(fn -> ExJagaimoBlog.Readonly.reset!() end)
      ExJagaimoBlog.Readonly.enable()
      post(ctx.author, ~p"/posts/#{ctx.draft}/share")
      refute ExJagaimoBlog.Repo.reload!(ctx.draft).share_token
    end

    test "isn't offered for a post that's already published", ctx do
      live = insert(:post, blog: ctx.blog)
      assert_error_sent 404, fn -> post(ctx.author, ~p"/posts/#{live}/share") end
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
      assert redirected_to(conn) == CommonViewHelpers.permalink_path(conn, post)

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

    test "shows the post's current manual summary in the edit form", %{conn: conn, post: post} do
      {:ok, post} = ExJagaimoBlog.Blogs.update_post(post, %{"summary" => "A manual summary"})

      html = html_response(get(conn, ~p"/posts/#{post}/edit"), 200)

      assert html =~ "A manual summary"
    end

    test "shows the AI summary in the edit form only while it matches the post", %{
      conn: conn,
      post: post
    } do
      refute html_response(get(conn, ~p"/posts/#{post}/edit"), 200) =~ "generated-summary"

      post =
        post
        |> Ecto.Changeset.change(
          generated_summary: "An AI summary",
          generated_summary_digest: ExJagaimoBlog.SocialCards.content_digest(post)
        )
        |> ExJagaimoBlog.Repo.update!()

      html = html_response(get(conn, ~p"/posts/#{post}/edit"), 200)
      assert html =~ "generated-summary"
      assert html =~ "An AI summary"

      {:ok, post} = ExJagaimoBlog.Blogs.update_post(post, %{"title" => "Changed"})
      refute html_response(get(conn, ~p"/posts/#{post}/edit"), 200) =~ "An AI summary"
    end

    test "updates the post's summary", %{conn: conn, post: post} do
      conn = put(conn, ~p"/posts/#{post}", post: %{"summary" => "A new manual summary"})
      assert redirected_to(conn) == CommonViewHelpers.permalink_path(conn, post)

      assert ExJagaimoBlog.Blogs.get_post!(post.id).summary == "A new manual summary"
    end

    test "clearing the summary field removes the manual override", %{conn: conn, post: post} do
      {:ok, post} = ExJagaimoBlog.Blogs.update_post(post, %{"summary" => "A manual summary"})

      conn = put(conn, ~p"/posts/#{post}", post: %{"summary" => ""})
      assert redirected_to(conn) == CommonViewHelpers.permalink_path(conn, post)

      assert ExJagaimoBlog.Blogs.get_post!(post.id).summary in [nil, ""]
    end

    test "saving a post pings the WebSub hub for the blog's feed and archive atom urls", %{
      conn: conn,
      blog: blog,
      post: post
    } do
      test_pid = self()

      Application.put_env(:ex_jagaimo_blog, ExJagaimoBlog.WebSub, enabled: true)

      Application.put_env(:ex_jagaimo_blog, :websub_request_fn, fn %Finch.Request{body: body},
                                                                   _pool ->
        send(test_pid, {:pinged, body})
        {:ok, %Finch.Response{status: 204, body: ""}}
      end)

      on_exit(fn ->
        Application.delete_env(:ex_jagaimo_blog, ExJagaimoBlog.WebSub)
        Application.delete_env(:ex_jagaimo_blog, :websub_request_fn)
      end)

      conn = put(conn, ~p"/posts/#{post}", post: %{"title" => "An updated title"})
      assert redirected_to(conn) == CommonViewHelpers.permalink_path(conn, post)

      pinged_urls =
        for _ <- 1..4 do
          assert_receive {:pinged, body}, 500
          %{"hub.topic" => topic} = URI.decode_query(body)
          topic
        end

      assert Enum.sort(pinged_urls) ==
               Enum.sort([
                 "https://#{blog.host}/feed.atom",
                 "https://#{blog.host}/archive.atom",
                 "http://#{blog.host}/feed.atom",
                 "http://#{blog.host}/archive.atom"
               ])
    end
  end

  describe "unpublish" do
    setup %{conn: conn} do
      blog = insert(:blog)
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      post = insert(:post, blog: blog, user: user, title: "Taken down")
      %{conn: Map.put(conn, :host, blog.host), blog: blog, user: user, post: post}
    end

    test "an author can take a post down from its page", %{conn: conn, user: user, post: post} do
      author_conn = log_in_user(conn, user)
      assert author_conn |> get(~p"/posts/#{post}") |> html_response(200) =~ "Unpublish"

      assert author_conn |> put(~p"/posts/#{post}/unpublish") |> redirected_to() ==
               ~p"/posts/drafts"

      assert author_conn |> get(~p"/posts/drafts") |> html_response(200) =~ "Taken down"
      refute conn |> get(~p"/archive") |> html_response(200) =~ "Taken down"
      refute conn |> get(~p"/feed.atom") |> response(200) =~ "Taken down"
      assert_error_sent 404, fn -> get(conn, ~p"/posts/#{post}") end
    end

    test "nobody else can", %{conn: conn, post: post} do
      refute conn |> get(~p"/posts/#{post}") |> html_response(200) =~ "Unpublish"
      assert conn |> put(~p"/posts/#{post}/unpublish") |> redirected_to() == ~p"/users/log-in"

      outsider = ExJagaimoBlog.AccountsFixtures.user_fixture()
      assert conn |> log_in_user(outsider) |> put(~p"/posts/#{post}/unpublish") |> response(403)

      other_author = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: other_author, blog: insert(:blog))

      assert conn
             |> log_in_user(other_author)
             |> put(~p"/posts/#{post}/unpublish")
             |> response(403)

      assert ExJagaimoBlog.Blogs.get_post!(post.id).status == "published"
    end

    test "is blocked in readonly mode", %{conn: conn, user: user, post: post} do
      on_exit(fn -> ExJagaimoBlog.Readonly.reset!() end)
      conn = log_in_user(conn, user)
      ExJagaimoBlog.Readonly.enable()

      assert conn |> put(~p"/posts/#{post}/unpublish") |> redirected_to() == ~p"/posts"
      assert conn |> put(~p"/posts/#{post}/pin") |> redirected_to() == ~p"/posts"
      assert conn |> delete(~p"/posts/#{post}/pin") |> redirected_to() == ~p"/posts"
      assert ExJagaimoBlog.Blogs.get_post!(post.id).status == "published"
    end
  end

  describe "readonly mode" do
    setup %{conn: conn} do
      blog = insert(:blog)
      on_exit(fn -> ExJagaimoBlog.Readonly.reset!() end)
      %{conn: Map.put(conn, :host, blog.host), blog: blog}
    end

    test "rejects creating a new draft post while readonly mode is active", %{
      conn: conn,
      blog: blog
    } do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      conn = conn |> log_in_user(user)

      ExJagaimoBlog.Readonly.enable()

      conn = get(conn, ~p"/posts/new")

      assert redirected_to(conn) == ~p"/posts"
      refute ExJagaimoBlog.Repo.get_by(ExJagaimoBlog.Blogs.Post, blog_id: blog.id)
    end

    test "rejects autosaving while readonly mode is active", %{conn: conn, blog: blog} do
      user = ExJagaimoBlog.AccountsFixtures.user_fixture()
      insert(:authorship, user: user, blog: blog)
      post = insert(:post, blog: blog, user: user, status: "draft")
      conn = conn |> log_in_user(user)

      ExJagaimoBlog.Readonly.enable()

      conn = patch(conn, ~p"/posts/#{post}/autosave", %{"post" => %{"title" => "blocked"}})

      assert redirected_to(conn) == ~p"/posts"
      refute ExJagaimoBlog.Repo.get_by(ExJagaimoBlog.Blogs.Post, title: "blocked")
    end
  end
end
