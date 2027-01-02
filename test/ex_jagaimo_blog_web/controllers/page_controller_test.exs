defmodule ExJagaimoBlogWeb.PageControllerTest do
  use ExJagaimoBlogWeb.ConnCase

  alias ExJagaimoBlog.Pages

  setup %{conn: conn} do
    blog = insert(:blog, host: "blog.example.com")
    author = insert(:user)
    insert(:authorship, user: author, blog: blog)
    conn = %{conn | host: blog.host}
    %{conn: conn, author: log_in_user(conn, author), blog: blog}
  end

  @attrs %{"title" => "About", "body" => "<p>Hello.</p>", "published" => "true"}

  describe "readers" do
    test "can read a published page", ctx do
      insert(:page, blog: ctx.blog, slug: "about", title: "About", body: "<p>I like soup.</p>")
      html = ctx.conn |> get(~p"/pages/about") |> html_response(200)

      assert html =~ "<title>About</title>"
      assert html =~ "<p>I like soup.</p>"
      assert html =~ ~s(<link rel="canonical" href="https://blog.example.com/pages/about">)
      assert html =~ ~s(<meta property="og:description" content="I like soup.">)
      refute html =~ "/pages/about/edit"
    end

    test "can't see unpublished pages or another blog's", ctx do
      insert(:page, blog: ctx.blog, slug: "unfinished", published: false)
      insert(:page, slug: "elsewhere")

      for slug <- ["unfinished", "elsewhere", "missing"] do
        assert_error_sent 404, fn -> get(ctx.conn, ~p"/pages/#{slug}") end
      end
    end

    test "find published pages in the blog's header, and in the sitemap", ctx do
      insert(:page, blog: ctx.blog, slug: "about", title: "About")
      insert(:page, blog: ctx.blog, slug: "unfinished", title: "Unfinished", published: false)

      for path <- ["/", "/archive"] do
        document = ctx.conn |> get(path) |> html_response(200) |> Floki.parse_document!()

        assert Floki.attribute(document, "header nav[aria-label=Pages] a", "href") == [
                 "/pages/about"
               ]

        assert [_] = Floki.find(document, "a[href='/pages/about']")
      end

      sitemap = ctx.conn |> get("/sitemap.xml") |> response(200)
      assert sitemap =~ "<loc>https://blog.example.com/pages/about</loc>"
      refute sitemap =~ "unfinished"
    end

    test "see no links in the header when there are no pages", ctx do
      for path <- ["/", "/archive"],
          do: refute(ctx.conn |> get(path) |> html_response(200) =~ ~s(aria-label="Pages"))
    end
  end

  describe "authors" do
    test "can create a page and see it", ctx do
      assert ctx.author |> get(~p"/pages/new") |> html_response(200) =~ "data-tiptap-editor"
      conn = post(ctx.author, ~p"/pages", page: @attrs)
      assert redirected_to(conn) == ~p"/pages/about"
      assert ctx.conn |> get(~p"/pages/about") |> html_response(200) =~ "<p>Hello.</p>"
    end

    test "can see an unpublished page, marked as such", ctx do
      insert(:page, blog: ctx.blog, slug: "unfinished", published: false)
      html = ctx.author |> get(~p"/pages/unfinished") |> html_response(200)
      assert html =~ "isn&#39;t published"
      assert html =~ ~s(href="/pages/unfinished/edit")
    end

    test "can change a page, including its address", ctx do
      page = insert(:page, blog: ctx.blog, slug: "about")
      assert ctx.author |> get(~p"/pages/#{page}/edit") |> html_response(200) =~ page.title
      conn = put(ctx.author, ~p"/pages/#{page}", page: %{"slug" => "me", "title" => "Me"})
      assert redirected_to(conn) == ~p"/pages/me"
    end

    test "see what's wrong when a page can't be saved", ctx do
      page = insert(:page, blog: ctx.blog, slug: "about")
      html = ctx.author |> post(~p"/pages", page: %{@attrs | "title" => ""}) |> html_response(200)
      assert html =~ "can&#39;t be blank"

      html = ctx.author |> put(~p"/pages/#{page}", page: %{"slug" => "a b"}) |> html_response(200)
      assert html =~ ~s(action="/pages/about")
    end

    test "can list and delete pages", ctx do
      page = insert(:page, blog: ctx.blog, title: "Old page", published: false)
      assert ctx.author |> get(~p"/pages") |> html_response(200) =~ "Old page"
      assert ctx.author |> delete(~p"/pages/#{page}") |> redirected_to() == ~p"/pages"
      assert Pages.list_pages(ctx.blog) == []
    end
  end

  test "nobody else can list, create, change or delete pages", ctx do
    page = insert(:page, blog: ctx.blog, title: "Original")
    other_author = insert(:user)
    insert(:authorship, user: other_author, blog: insert(:blog))

    attempts = [
      &get(&1, ~p"/pages"),
      &get(&1, ~p"/pages/new"),
      &post(&1, ~p"/pages", page: @attrs),
      &get(&1, ~p"/pages/#{page}/edit"),
      &put(&1, ~p"/pages/#{page}", page: %{"title" => "Changed"}),
      &delete(&1, ~p"/pages/#{page}")
    ]

    for attempt <- attempts do
      assert ctx.conn |> attempt.() |> redirected_to() == ~p"/users/log-in"
      assert ctx.conn |> log_in_user(other_author) |> attempt.() |> response(403)
    end

    assert [%{title: "Original"}] = Pages.list_pages(ctx.blog)
  end

  test "an author can't reach another blog's page through their own blog", ctx do
    elsewhere = insert(:page, slug: "elsewhere")

    for attempt <- [
          &get(&1, ~p"/pages/#{elsewhere}/edit"),
          &put(&1, ~p"/pages/#{elsewhere}", page: %{"title" => "Changed"}),
          &delete(&1, ~p"/pages/#{elsewhere}")
        ] do
      assert_error_sent 404, fn -> attempt.(ctx.author) end
    end
  end

  test "nothing can be changed in read-only mode", ctx do
    page = insert(:page, blog: ctx.blog, title: "Original")
    on_exit(fn -> ExJagaimoBlog.Readonly.reset!() end)
    ExJagaimoBlog.Readonly.enable()

    post(ctx.author, ~p"/pages", page: @attrs)
    put(ctx.author, ~p"/pages/#{page}", page: %{"title" => "Changed"})
    delete(ctx.author, ~p"/pages/#{page}")
    assert [%{title: "Original"}] = Pages.list_pages(ctx.blog)
  end

  test "a host with no blog has no pages", %{conn: conn} do
    conn = get(%{conn | host: "unknown.example"}, ~p"/pages/about")
    assert redirected_to(conn) == ~p"/blogs"
  end
end
