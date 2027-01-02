defmodule ExJagaimoBlogWeb.PostHistoryTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.PostHistory
  alias ExJagaimoBlog.Repo

  setup %{conn: conn} do
    user = insert(:user, name: "Potato Fan")
    blog = insert(:blog)
    insert(:authorship, user: user, blog: blog)
    conn = %{conn | host: blog.host}
    post = insert(:post, blog: blog, user: user, title: "Soup", story: "<p>First try</p>")

    {:ok, post} =
      Blogs.update_post(post, %{"title" => "Stew", "story" => "<p>Second try</p>"}, user)

    [current, old] = PostHistory.list(post)

    %{
      author: log_in_user(conn, user),
      visitor: conn,
      blog: blog,
      user: user,
      post: post,
      current: current,
      old: old
    }
  end

  test "an author can find, read and restore an earlier version", ctx do
    html = ctx.author |> get(~p"/posts/#{ctx.post}/edit") |> html_response(200)
    assert html =~ ~p"/posts/#{ctx.post}/history"

    html = ctx.author |> get(~p"/posts/#{ctx.post}/history") |> html_response(200)
    for text <- ["Soup", "Stew", "Current version", "Potato Fan"], do: assert(html =~ text)

    path = ~p"/posts/#{ctx.post}/history/#{ctx.old}"
    assert html =~ path
    html = ctx.author |> get(path) |> html_response(200)
    assert html =~ "First try"
    assert html =~ path <> "/restore"

    conn = post(ctx.author, path <> "/restore")
    assert redirected_to(conn) =~ ~r"^/archive/"
    assert %{title: "Soup", story: "<p>First try</p>"} = Repo.reload!(ctx.post)
  end

  test "the current version has nothing to restore", ctx do
    html =
      ctx.author |> get(~p"/posts/#{ctx.post}/history/#{ctx.current}") |> html_response(200)

    refute html =~ "/restore"
  end

  test "a restored draft stays private", ctx do
    draft =
      insert(:post, blog: ctx.blog, status: "draft", slug: nil, publish_at: nil, title: "Hi")

    patch(ctx.author, ~p"/posts/#{draft}/autosave", %{"post" => %{"title" => "Bye"}})
    assert [%{user_id: user_id}, old] = PostHistory.list(draft)
    assert user_id == ctx.user.id

    conn = post(ctx.author, ~p"/posts/#{draft}/history/#{old}/restore")
    assert redirected_to(conn) == ~p"/posts/#{draft}/preview"
    assert %{title: "Hi", status: "draft"} = Repo.reload!(draft)
  end

  test "a version that couldn't be published isn't restored to a published post", ctx do
    {:ok, post} = Blogs.autosave_post(ctx.post, %{"title" => ""}, ctx.user)
    [blank | _] = PostHistory.list(post)
    {:ok, post} = Blogs.update_post(post, %{"title" => "Stew"}, ctx.user)

    conn = post(ctx.author, ~p"/posts/#{post}/history/#{blank}/restore")
    assert redirected_to(conn) == ~p"/posts/#{post}/history/#{blank}"
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "title"
    assert Repo.reload!(post).title == "Stew"
  end

  test "a post with no changes yet says so", ctx do
    post = insert(:post, blog: ctx.blog)
    html = ctx.author |> get(~p"/posts/#{post}/history") |> html_response(200)
    assert html =~ "No earlier versions yet"
  end

  test "only the blog's authors can see or restore versions", ctx do
    path = ~p"/posts/#{ctx.post}/history"
    version = ~p"/posts/#{ctx.post}/history/#{ctx.old}"
    outsider = log_in_user(ctx.visitor, insert(:user))

    for {conn, check} <- [
          {ctx.visitor, &(redirected_to(&1) == ~p"/users/log-in")},
          {outsider, &(response(&1, 403) != nil)}
        ] do
      assert conn |> get(path) |> check.()
      assert conn |> get(version) |> check.()
      assert conn |> post(version <> "/restore") |> check.()
    end

    assert Repo.reload!(ctx.post).title == "Stew"
  end

  test "another post's or blog's version can't be reached", ctx do
    other = insert(:post, blog: ctx.blog)
    elsewhere = insert(:blog)
    insert(:authorship, user: ctx.user, blog: elsewhere)

    assert_error_sent 404, fn -> get(ctx.author, ~p"/posts/#{other}/history/#{ctx.old}") end

    assert_error_sent 404, fn ->
      post(ctx.author, ~p"/posts/#{other}/history/#{ctx.old}/restore")
    end

    assert_error_sent 404, fn ->
      get(%{ctx.author | host: elsewhere.host}, ~p"/posts/#{ctx.post}/history")
    end
  end

  test "unsaved changes come back in the editor, and can be discarded", ctx do
    patch(ctx.author, ~p"/posts/#{ctx.post}/autosave", %{
      "post" => %{"title" => "Half a ti", "story" => "<p>Third tr</p>"}
    })

    live = ctx.visitor |> get("/archive") |> html_response(200)
    assert live =~ "Second try"
    refute live =~ "Third tr"

    html = ctx.author |> get(~p"/posts/#{ctx.post}/edit") |> html_response(200)
    for text <- ["Half a ti", "Third tr", "unsaved changes"], do: assert(html =~ text)
    html = ctx.author |> get(~p"/posts/#{ctx.post}/history") |> html_response(200)
    for text <- ["Half a ti", "Unsaved changes", "Current version"], do: assert(html =~ text)

    conn = delete(ctx.author, ~p"/posts/#{ctx.post}/autosave")
    assert redirected_to(conn) == ~p"/posts/#{ctx.post}/edit"
    html = ctx.author |> get(~p"/posts/#{ctx.post}/edit") |> html_response(200)
    assert html =~ "Second try"
    for text <- ["Half a ti", "unsaved changes"], do: refute(html =~ text)
  end

  test "only the blog's authors can discard unsaved changes", ctx do
    path = ~p"/posts/#{ctx.post}/autosave"
    assert ctx.visitor |> delete(path) |> redirected_to() == ~p"/users/log-in"
    assert ctx.visitor |> log_in_user(insert(:user)) |> delete(path) |> response(403)
  end
end
