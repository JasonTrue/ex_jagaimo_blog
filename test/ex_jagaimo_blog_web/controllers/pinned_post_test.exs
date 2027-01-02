defmodule ExJagaimoBlogWeb.PinnedPostTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlog.Blogs

  setup %{conn: conn} do
    blog = insert(:blog)
    author = insert(:user)
    insert(:authorship, user: author, blog: blog)

    [old, middle, new] =
      for {title, day} <- [{"Old", 1}, {"Middle", 2}, {"New", 3}] do
        insert(:post,
          blog: blog,
          user: author,
          title: title,
          slug: String.downcase(title),
          publish_at: DateTime.new!(Date.new!(2011, 2, day), ~T[10:00:00])
        )
      end

    conn = %{conn | host: blog.host}

    %{
      conn: conn,
      author: log_in_user(conn, author),
      blog: blog,
      old: old,
      middle: middle,
      new: new
    }
  end

  # The top post's title, then those under "More posts".
  defp landing(conn) do
    document = conn |> get(~p"/") |> html_response(200) |> Floki.parse_document!()

    {document |> Floki.find("main article h1") |> Floki.text() |> String.trim(),
     for(
       link <- Floki.find(document, "main section li a"),
       do: link |> Floki.text() |> String.trim()
     )}
  end

  test "a pinned post stays at the top of the landing page, listed once", ctx do
    assert landing(ctx.conn) == {"New", ["Middle", "Old"]}

    assert ctx.author |> put(~p"/posts/#{ctx.middle}/pin") |> redirected_to() == ~p"/"
    assert landing(ctx.conn) == {"Middle", ["New", "Old"]}
    assert ctx.conn |> get(~p"/") |> html_response(200) =~ "Pinned"

    # Pinning another replaces it.
    put(ctx.author, ~p"/posts/#{ctx.old}/pin")
    assert landing(ctx.conn) == {"Old", ["New", "Middle"]}

    assert ctx.author |> delete(~p"/posts/#{ctx.old}/pin") |> redirected_to() == ~p"/"
    assert landing(ctx.conn) == {"New", ["Middle", "Old"]}
    refute ctx.conn |> get(~p"/") |> html_response(200) =~ "Pinned"
  end

  test "an old pinned post doesn't make the list longer", ctx do
    insert_list(6, :post, blog: ctx.blog)
    put(ctx.author, ~p"/posts/#{ctx.old}/pin")
    assert {"Old", more} = landing(ctx.conn)
    assert length(more) == 5
  end

  test "unpinning a post that isn't pinned leaves the pinned one", ctx do
    put(ctx.author, ~p"/posts/#{ctx.old}/pin")
    delete(ctx.author, ~p"/posts/#{ctx.middle}/pin")
    assert {"Old", _} = landing(ctx.conn)
  end

  test "unpublishing or deleting a post unpins it", ctx do
    put(ctx.author, ~p"/posts/#{ctx.old}/pin")
    {:ok, draft} = Blogs.unpublish_post(ctx.old)
    assert landing(ctx.conn) == {"New", ["Middle"]}

    {:ok, _} = Blogs.update_post(draft, %{"title" => "Old"})
    assert {"New", _} = landing(ctx.conn)

    put(ctx.author, ~p"/posts/#{ctx.middle}/pin")
    {:ok, _} = Blogs.delete_post(ctx.middle)
    assert {"New", _} = landing(ctx.conn)
  end

  test "the archive keeps its order", ctx do
    put(ctx.author, ~p"/posts/#{ctx.old}/pin")
    document = ctx.conn |> get(~p"/archive") |> html_response(200) |> Floki.parse_document!()
    titles = for h1 <- Floki.find(document, "main h1"), do: h1 |> Floki.text() |> String.trim()
    assert titles == ["New", "Middle", "Old"]
  end

  test "authors get a button for it on a post's page, and readers don't", ctx do
    path = "/archive/2011/2/1/old"
    pin = ~s(data-to="/posts/#{ctx.old.slug}/pin")

    html = ctx.author |> get(path) |> html_response(200)
    assert html =~ pin
    assert html =~ "Pin to front page"
    refute ctx.conn |> get(path) |> html_response(200) =~ pin

    put(ctx.author, ~p"/posts/#{ctx.old}/pin")
    assert ctx.author |> get(path) |> html_response(200) =~ "Unpin"
  end

  test "only the blog's authors can pin, and only its published posts", ctx do
    assert ctx.conn |> put(~p"/posts/#{ctx.old}/pin") |> redirected_to() == ~p"/users/log-in"

    outsider = log_in_user(ctx.conn, insert(:user))
    assert outsider |> put(~p"/posts/#{ctx.old}/pin") |> response(403)
    assert outsider |> delete(~p"/posts/#{ctx.old}/pin") |> response(403)

    draft = insert(:post, blog: ctx.blog, status: "draft")
    elsewhere = insert(:post)

    for post <- [draft, elsewhere],
        do: assert_error_sent(404, fn -> put(ctx.author, ~p"/posts/#{post}/pin") end)

    assert {"New", _} = landing(ctx.conn)
  end
end
