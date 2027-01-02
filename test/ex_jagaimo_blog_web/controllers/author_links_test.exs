defmodule ExJagaimoBlogWeb.AuthorLinksTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlog.Accounts

  @urls ["https://github.com/potato", "https://potato.example/?a=1&b=2"]

  setup %{conn: conn} do
    blog = insert(:blog)
    user = ExJagaimoBlog.AccountsFixtures.user_fixture()
    insert(:authorship, user: user, blog: blog)
    post = insert(:post, blog: blog, user: user)
    %{conn: %{conn | host: blog.host}, user: user, post: post}
  end

  defp add_links(user) do
    rows = [%{"url" => hd(@urls)}, %{"url" => List.last(@urls), "label" => "My <site>"}]
    {:ok, _} = Accounts.update_user_links(user, %{"links" => rows})
  end

  defp page(conn, path), do: conn |> get(path) |> html_response(200) |> Floki.parse_document!()

  defp structured_data(html) do
    [{"script", _, [json]}] = Floki.find(html, ~s(script[type="application/ld+json"]))
    Jason.decode!(json)
  end

  test "the author's page lists their links by name", ctx do
    add_links(ctx.user)
    html = page(ctx.conn, ~p"/authors/#{ctx.user}")
    links = Floki.find(html, "[data-author-links] a[rel=me]")

    assert Floki.attribute(links, "href") == @urls
    assert Enum.map(links, &(&1 |> Floki.text() |> String.trim())) == ["GitHub", "My <site>"]
    assert length(Floki.find(links, "svg, .hero-globe-alt")) == 2

    assert %{"@type" => "ProfilePage", "mainEntity" => %{"sameAs" => @urls}} =
             structured_data(html)
  end

  test "a post shows them as icons with names for screen readers", ctx do
    add_links(ctx.user)
    html = page(ctx.conn, ~p"/posts/#{ctx.post}")
    links = Floki.find(html, "address [data-author-links] a[rel=me]")

    assert Floki.attribute(links, "href") == @urls
    assert Floki.attribute(links, "aria-label") == ["GitHub", "My <site>"]
    assert structured_data(html)["author"]["sameAs"] == @urls
  end

  test "the landing page's top post shows them, but archive lists don't repeat them", ctx do
    add_links(ctx.user)
    assert [_] = ctx.conn |> page("/") |> Floki.find("[data-author-links]")
    assert [] = ctx.conn |> page("/archive") |> Floki.find("[data-author-links]")
  end

  test "nothing is shown for an author without links", ctx do
    for path <- ["/", ~p"/authors/#{ctx.user}", ~p"/posts/#{ctx.post}"] do
      assert [] = ctx.conn |> page(path) |> Floki.find("[data-author-links]")
    end
  end

  test "only authors are offered the links editor in their settings", ctx do
    reader = ExJagaimoBlog.AccountsFixtures.user_fixture()

    assert ctx.conn |> log_in_user(ctx.user) |> get(~p"/users/settings") |> html_response(200) =~
             "author-links-form"

    refute ctx.conn |> log_in_user(reader) |> get(~p"/users/settings") |> html_response(200) =~
             "author-links-form"
  end
end
