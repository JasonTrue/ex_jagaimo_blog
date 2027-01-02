defmodule ExJagaimoBlogWeb.PinnedPostTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Images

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

  defp landing(conn), do: conn |> get(~p"/") |> html_response(200) |> Floki.parse_document!()

  defp pinned(conn), do: conn |> landing() |> texts("aside[data-pinned-posts] h3 a")

  defp texts(document, selector),
    do: for(node <- Floki.find(document, selector), do: node |> Floki.text() |> String.trim())

  test "pinned posts are summary cards beside the latest posts, newest pin first", ctx do
    assert ctx.conn |> landing() |> Floki.find("[data-pinned-posts]") == []

    {:ok, _} = Blogs.update_post(ctx.old, %{"summary" => "All about soup."})
    assert ctx.author |> put(~p"/posts/#{ctx.old}/pin") |> redirected_to() == ~p"/"
    put(ctx.author, ~p"/posts/#{ctx.middle}/pin")

    document = landing(ctx.conn)
    assert texts(document, "aside[data-pinned-posts] h3 a") == ["Middle", "Old"]
    assert [_, "All about soup."] = texts(document, "aside[data-pinned-posts] h3 + p")

    assert ["/archive/2011/2/2/middle", "/archive/2011/2/1/old"] =
             Floki.attribute(document, "aside[data-pinned-posts] h3 a", "href")

    # The latest posts are as they were.
    assert texts(document, "main article h1") == ["New"]
    assert texts(document, "main section li a") == ["Middle", "Old"]

    assert ctx.author |> delete(~p"/posts/#{ctx.old}/pin") |> redirected_to() == ~p"/"
    assert pinned(ctx.conn) == ["Middle"]
  end

  test "a pinned post's card has its social card image, if it has one", ctx do
    {:ok, chosen} =
      Blogs.update_post(ctx.old, %{"social_image_url" => "https://example.com/a.jpg"})

    in_story =
      insert(:post, blog: ctx.blog, story: ~s(<p>Hi</p><img src="https://example.com/b.jpg">))

    for post <- [chosen, in_story, insert(:post, blog: ctx.blog, story: "<p>No image</p>")],
        do: :ok = Blogs.pin_post(post)

    images = ctx.conn |> landing() |> Floki.find("aside[data-pinned-posts] li img")

    assert Floki.attribute(images, "src") == [
             "https://example.com/b.jpg",
             "https://example.com/a.jpg"
           ]

    # The title says what the card is about.
    assert Floki.attribute(images, "alt") == ["", ""]
  end

  test "a pinned post's card loads a small copy of an uploaded photo", ctx do
    attrs = %{user_id: ctx.old.user_id, blog_id: ctx.blog.id, post_id: ctx.old.id}
    {:ok, image} = Images.create_image(Map.put(attrs, :type, "post_embed"))
    {:ok, image} = Images.put_variants(image, %{"640" => "small.webp"})
    story = ~s(<img src="#{Images.public_url(image, ctx.blog)}">)
    {:ok, post} = Blogs.update_post(ctx.old, %{"story" => story})
    :ok = Blogs.pin_post(post)

    [srcset] =
      ctx.conn
      |> landing()
      |> Floki.attribute("aside[data-pinned-posts] li img", "srcset")

    assert srcset =~ ~r"/small.webp 640w$"
  end

  test "another blog's pinned posts aren't shown", ctx do
    :ok = Blogs.pin_post(insert(:post))
    assert pinned(ctx.conn) == []
  end

  test "unpublishing or deleting a post unpins it", ctx do
    put(ctx.author, ~p"/posts/#{ctx.old}/pin")
    {:ok, draft} = Blogs.unpublish_post(Blogs.get_post!(ctx.old.id))
    assert pinned(ctx.conn) == []

    {:ok, _} = Blogs.update_post(draft, %{"title" => "Old"})
    assert pinned(ctx.conn) == []

    put(ctx.author, ~p"/posts/#{ctx.middle}/pin")
    {:ok, _} = Blogs.delete_post(ctx.middle)
    assert pinned(ctx.conn) == []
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

    assert pinned(ctx.conn) == []
  end
end
