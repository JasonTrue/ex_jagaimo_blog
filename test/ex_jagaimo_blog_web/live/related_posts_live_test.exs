defmodule ExJagaimoBlogWeb.RelatedPostsLiveTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlogWeb.RelatedPostsLive

  setup %{conn: conn} do
    blog = insert(:blog)

    [soup, stew, plain] =
      for {title, day} <- [{"Soup", 3}, {"Stew", 2}, {"Plain", 1}] do
        insert(:post,
          blog: blog,
          title: title,
          slug: String.downcase(title),
          publish_at: DateTime.new!(Date.new!(2011, 2, day), ~T[10:00:00])
        )
      end

    Repo.insert_all("related_posts", [
      %{post_id: soup.id, related_post_id: stew.id, score: 0.5}
    ])

    %{conn: %{conn | host: blog.host}, soup: soup, stew: stew, plain: plain}
  end

  defp open(ctx) do
    session = %{"post_id" => ctx.soup.id, "path" => "/archive/2011/2/3/soup"}
    {:ok, view, _html} = live_isolated(ctx.conn, RelatedPostsLive, session: session)
    view
  end

  test "fetches the related posts when clicked, and hides them when clicked again", ctx do
    view = open(ctx)
    refute has_element?(view, "li")

    view |> element("button[aria-expanded=false]", "Related posts...") |> render_click()
    assert has_element?(view, "li a[href='/archive/2011/2/2/stew']", "Stew")

    view |> element("button[aria-expanded=true]") |> render_click()
    refute has_element?(view, "li")
  end

  test "says so if the related posts have gone since the page was opened", ctx do
    view = open(ctx)
    Repo.delete!(ctx.stew)
    assert view |> element("button") |> render_click() =~ "No related posts any more"
  end

  test "lists of posts offer it only for posts that have any, without listing them", ctx do
    for path <- ["/", "/archive"] do
      document = ctx.conn |> get(path) |> html_response(200) |> Floki.parse_document!()

      # An ordinary link to the post's own list, until the page has connected.
      assert document
             |> Floki.find("a")
             |> Enum.filter(&(Floki.text(&1) =~ "Related posts..."))
             |> Floki.attribute("href") ==
               ["/archive/2011/2/3/soup#related-posts"]

      assert Floki.find(document, "[data-related-posts]") == []
      ids = document |> Floki.find("[id]") |> Floki.attribute("id")
      assert ids -- Enum.uniq(ids) == []
    end
  end

  test "a post's own page lists them straight away", ctx do
    html = ctx.conn |> get("/archive/2011/2/3/soup") |> html_response(200)
    assert html =~ ~s(id="related-posts")
    refute html =~ "Related posts..."
  end
end
