defmodule ExJagaimoBlogWeb.TimeZoneTest do
  use ExJagaimoBlogWeb.ConnCase

  alias ExJagaimoBlogWeb.SearchHTML

  setup %{conn: conn} do
    user = insert(:user)
    blog = insert(:blog, time_zone: "Asia/Tokyo")
    insert(:authorship, user: user, blog: blog)

    post =
      insert(:post,
        blog: blog,
        user: user,
        title: "New year",
        slug: "new-year",
        publish_at: ~U[2026-12-31 23:30:00Z],
        time_zone: "Asia/Tokyo"
      )

    visitor = %{conn | host: blog.host}
    %{blog: blog, post: post, visitor: visitor, author: log_in_user(visitor, user)}
  end

  @path "/archive/2027/1/1/new-year"

  test "a post's page and address use its own date", ctx do
    html = ctx.visitor |> get(@path) |> html_response(200)
    assert html =~ "January 1, 2027, 8:30 AM"
    assert html =~ "https://#{ctx.blog.host}#{@path}"
  end

  test "the home page, feeds and sitemap link to that address", ctx do
    for path <- ["/", "/archive", "/feed.atom", "/archive.atom", "/sitemap.xml"] do
      assert ctx.visitor |> get(path) |> response(200) =~ @path, "no link on #{path}"
    end
  end

  test "feeds keep the exact moment", ctx do
    assert ctx.visitor |> get("/archive.atom") |> response(200) =~
             "<published>2026-12-31T23:30:00Z</published>"
  end

  test "the next post is linked by its own date", ctx do
    older = insert(:post, blog: ctx.blog, publish_at: ~U[2026-12-01 00:00:00Z])

    path = "/archive/2026/12/1/#{older.slug}"
    assert ctx.visitor |> get(path) |> html_response(200) =~ @path
  end

  test "a wrong date leads to the right address", ctx do
    conn = get(ctx.visitor, "/archive/2026/12/31/new-year")
    assert redirected_to(conn, 301) == @path
  end

  test "a wrong date doesn't reveal drafts, other blogs' posts or unknown ones", ctx do
    insert(:post,
      blog: ctx.blog,
      slug: "secret",
      status: "draft",
      publish_at: ~U[2026-01-01 00:00:00Z]
    )

    insert(:post, slug: "elsewhere", publish_at: ~U[2026-01-01 00:00:00Z])

    for slug <- ~w(secret elsewhere missing #{ctx.post.id}) do
      assert_error_sent 404, fn -> get(ctx.visitor, "/archive/2020/1/1/#{slug}") end
    end
  end

  test "a search result links to the same address" do
    hit = %{"slug" => "new-year", "publish_at" => DateTime.to_unix(~U[2026-12-31 23:30:00Z])}

    assert SearchHTML.search_result_permalink_path(Map.put(hit, "time_zone", "Asia/Tokyo")) ==
             @path

    assert SearchHTML.search_result_permalink_path(hit) == "/archive/2026/12/31/new-year"
  end

  test "authors choose the zone in the blog's settings", ctx do
    html = ctx.author |> get(~p"/blogs/#{ctx.blog}/edit") |> html_response(200)
    assert html =~ "Time zone"

    assert html =~
             ~r/<option[^>]* selected[^>]*value="Asia\/Tokyo"|<option[^>]*value="Asia\/Tokyo"[^>]* selected/

    put(ctx.author, ~p"/blogs/#{ctx.blog}", blog: %{time_zone: "America/Los_Angeles"})
    assert ExJagaimoBlog.Repo.reload!(ctx.blog).time_zone == "America/Los_Angeles"
  end

  test "authors see when a draft was saved in the blog's zone", ctx do
    insert(:post,
      blog: ctx.blog,
      user: ctx.post.user,
      status: "draft",
      publish_at: nil,
      updated_at: ~U[2026-12-31 23:30:00Z]
    )

    assert ctx.author |> get(~p"/posts/drafts") |> html_response(200) =~ "2027-01-01 08:30"
  end
end
