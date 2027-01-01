defmodule ExJagaimoBlogWeb.Features.TableEditingTest do
  @moduledoc """
  Real-browser smoke tests for inserting and editing a table in the
  TipTap story editor -- driven through an actual headless Chromium via
  `PhoenixTest.Playwright`, since the table toolbar's commands
  (`tiptap_editor.js`) are plain DOM/JS, not something a unit test can
  exercise.
  """
  use ExJagaimoBlogWeb.FeatureCase, async: true

  defp visit_new_post(conn, blog, user) do
    blog_host = "#{blog.host}.localtest.me"
    token = ExJagaimoBlog.Accounts.generate_user_session_token(user)

    conn =
      PhoenixTest.Playwright.add_session_cookie(
        conn,
        [value: %{user_token: token}, domain: blog_host, path: "/"],
        ExJagaimoBlogWeb.Endpoint.session_options()
      )

    visit(conn, "http://#{blog_host}:4002/posts/new")
  end

  test "an author can insert a table, fill in a cell, and the change persists", %{conn: conn} do
    user = insert(:user)
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)

    conn
    |> visit_new_post(blog, user)
    |> click("button[aria-label='Insert table']")
    |> assert_has(".ProseMirror table th", count: 2)
    |> assert_has(".ProseMirror table td", count: 2)
    |> click(".ProseMirror table td:first-child")
    |> type(".ProseMirror", "Price")
    |> fill_in("Title", with: "A post with a table")
    |> click("button.btn-soft", "Save")

    post = ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, title: "A post with a table")

    assert post.story =~ "<table"
    assert post.story =~ "Price"
  end

  test "the row/column/table controls stay hidden until the cursor is inside a table", %{
    conn: conn
  } do
    user = insert(:user)
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)

    conn
    |> visit_new_post(blog, user)
    |> refute_has("button[aria-label='Add column after']")
    |> refute_has("button[aria-label='Delete table']")
    |> click("button[aria-label='Insert table']")
    |> assert_has("button[aria-label='Add column after']")
    |> assert_has("button[aria-label='Delete table']")
    |> click(".ProseMirror > p")
    |> refute_has("button[aria-label='Add column after']")
    |> refute_has("button[aria-label='Delete table']")
  end

  test "an author can add/remove rows and columns, and delete the whole table", %{conn: conn} do
    user = insert(:user)
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)

    session =
      conn
      |> visit_new_post(blog, user)
      |> click("button[aria-label='Insert table']")
      |> assert_has(".ProseMirror table tr", count: 2)
      |> click(".ProseMirror table td:first-child")
      |> click("button[aria-label='Add column after']")
      |> assert_has(".ProseMirror table th", count: 3)
      |> click("button[aria-label='Add row after']")
      |> assert_has(".ProseMirror table tr", count: 3)
      |> click("button[aria-label='Delete column']")
      |> assert_has(".ProseMirror table th", count: 2)
      |> click("button[aria-label='Delete row']")
      |> assert_has(".ProseMirror table tr", count: 2)

    session
    |> click("button[aria-label='Delete table']")
    |> refute_has(".ProseMirror table")
    |> fill_in("Title", with: "A post with a deleted table")
    |> click("button.btn-soft", "Save")

    post =
      ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, title: "A post with a deleted table")

    refute post.story =~ "<table"
  end
end
