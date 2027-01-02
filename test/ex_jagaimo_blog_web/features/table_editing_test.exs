defmodule ExJagaimoBlogWeb.Features.TableEditingTest do
  @moduledoc """
  Real-browser smoke tests for inserting and editing a table in the
  TipTap story editor -- driven through an actual headless Chromium via
  `PhoenixTest.Playwright`, since the table toolbar/handles' behavior
  (`tiptap_editor.js`) is plain DOM/JS, not something a unit test can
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

  defp start(conn) do
    user = insert(:user)
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)
    visit_new_post(conn, blog, user)
  end

  test "an author can insert a table, fill in a cell, and the change persists", %{conn: conn} do
    conn
    |> start()
    |> click("button[aria-label='Insert table']")
    # The editor takes focus back a frame later. Wait for that, or it can
    # redirect the text of a later fill_in into the story.
    |> assert_has(".ProseMirror-focused")
    |> assert_has(".ProseMirror table th", count: 2)
    |> assert_has(".ProseMirror table td", count: 2)
    |> click(".ProseMirror table td:first-child")
    |> type(".ProseMirror", "Price")
    |> fill_in("Title", with: "A post with a table")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form")

    post = ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, title: "A post with a table")

    assert post.story =~ "<table"
    assert post.story =~ "Price"
  end

  test "the \"Delete table\" control stays hidden until the cursor is inside a table, and removes it when clicked",
       %{conn: conn} do
    conn
    |> start()
    |> refute_has("button[aria-label='Delete table']")
    |> click("button[aria-label='Insert table']")
    |> assert_has("button[aria-label='Delete table']")
    |> click(".ProseMirror > p")
    |> refute_has("button[aria-label='Delete table']")
    |> click(".ProseMirror table td:first-child")
    |> click("button[aria-label='Delete table']")
    |> refute_has(".ProseMirror table")
  end

  test "opening a handle's menu highlights its row or column, and closing it removes the highlight",
       %{conn: conn} do
    conn
    |> start()
    |> click("button[aria-label='Insert table']")
    |> refute_has("[data-role='table-highlight']:not(.hidden)")
    |> click("button[aria-label='Row 1 handle']")
    |> assert_has("[data-role='table-highlight']:not(.hidden)")
    |> click("button[aria-label='Row 1 handle']")
    |> refute_has("[data-role='table-highlight']:not(.hidden)")
    |> click("button[aria-label='Column 1 handle']")
    |> assert_has("[data-role='table-highlight']:not(.hidden)")
  end

  test "a table shows a dotted outline while not being edited, and loses it while the cursor is inside it",
       %{conn: conn} do
    conn
    |> start()
    |> click("button[aria-label='Insert table']")
    # The cursor starts inside the just-inserted table, so it's "active"
    # (no outline, handles shown) until the cursor moves elsewhere.
    |> refute_has(".ProseMirror table.outline-dotted")
    |> click(".ProseMirror > p")
    |> assert_has(".ProseMirror table.outline-dotted")
    |> click(".ProseMirror table td:first-child")
    |> refute_has(".ProseMirror table.outline-dotted")
  end

  test "row/column handles only appear while the table is being actively edited", %{
    conn: conn
  } do
    conn
    |> start()
    |> refute_has("button[aria-label='Row 1 handle']")
    |> click("button[aria-label='Insert table']")
    |> assert_has("button[aria-label='Row 1 handle']")
    |> assert_has("button[aria-label='Row 2 handle']")
    |> assert_has("button[aria-label='Column 1 handle']")
    |> assert_has("button[aria-label='Column 2 handle']")
    # Moving the cursor out of the table hides the handles, same gating
    # as the "Delete table" control.
    |> click(".ProseMirror > p")
    |> refute_has("button[aria-label='Row 1 handle']")
    |> refute_has("button[aria-label='Column 1 handle']")
    |> click(".ProseMirror table td:first-child")
    |> assert_has("button[aria-label='Row 1 handle']")
    |> assert_has("button[aria-label='Column 1 handle']")
  end

  test "a row handle's menu items depend on that row's position", %{conn: conn} do
    session =
      conn
      |> start()
      |> click("button[aria-label='Insert table']")
      |> click("button[aria-label='Row 1 handle']")
      |> click("button[aria-label='Add row below']")
      |> assert_has("button[aria-label='Row 3 handle']")

    # first row: no "Move row up", has the header toggle
    session
    |> click("button[aria-label='Row 1 handle']")
    |> assert_has("button[aria-label='Add row above']")
    |> assert_has("button[aria-label='Add row below']")
    |> refute_has("button[aria-label='Move row up']")
    |> assert_has("button[aria-label='Move row down']")
    |> assert_has("button[aria-label='Header row']")
    |> assert_has("button[aria-label='Delete row']")
    |> click("button[aria-label='Row 1 handle']")

    # middle row: both moves, no header toggle
    session
    |> click("button[aria-label='Row 2 handle']")
    |> assert_has("button[aria-label='Move row up']")
    |> assert_has("button[aria-label='Move row down']")
    |> refute_has("button[aria-label='Header row']")
    |> click("button[aria-label='Row 2 handle']")

    # last row: no "Move row down", no header toggle
    session
    |> click("button[aria-label='Row 3 handle']")
    |> assert_has("button[aria-label='Move row up']")
    |> refute_has("button[aria-label='Move row down']")
    |> refute_has("button[aria-label='Header row']")
  end

  test "a column handle's menu items depend on that column's position", %{conn: conn} do
    session =
      conn
      |> start()
      |> click("button[aria-label='Insert table']")
      |> click("button[aria-label='Column 1 handle']")
      |> click("button[aria-label='Add column right']")
      |> assert_has("button[aria-label='Column 3 handle']")

    session
    |> click("button[aria-label='Column 1 handle']")
    |> assert_has("button[aria-label='Add column left']")
    |> assert_has("button[aria-label='Add column right']")
    |> refute_has("button[aria-label='Move column left']")
    |> assert_has("button[aria-label='Move column right']")
    |> assert_has("button[aria-label='Delete column']")
    |> click("button[aria-label='Column 1 handle']")

    session
    |> click("button[aria-label='Column 2 handle']")
    |> assert_has("button[aria-label='Move column left']")
    |> assert_has("button[aria-label='Move column right']")
    |> click("button[aria-label='Column 2 handle']")

    session
    |> click("button[aria-label='Column 3 handle']")
    |> assert_has("button[aria-label='Move column left']")
    |> refute_has("button[aria-label='Move column right']")
  end

  test "a row's handle menu can add, move, and delete rows, and the result persists", %{
    conn: conn
  } do
    # Row 1 is the default header row (withHeaderRow: true), so its cells
    # are <th>; row 2 (and any row added later) is a plain <td> row.
    conn
    |> start()
    # Title first: every table command refocuses the editor a frame later,
    # which could otherwise redirect this text into the story.
    |> fill_in("Title", with: "A post with row handle edits")
    |> click("button[aria-label='Insert table']")
    |> click(".ProseMirror table tr:first-child th:first-child")
    |> type(".ProseMirror", "top")
    |> click(".ProseMirror table tr:last-child td:first-child")
    |> type(".ProseMirror", "bottom")
    # "Add row below" on row 1 inserts a third, blank row between them
    |> click("button[aria-label='Row 1 handle']")
    |> click("button[aria-label='Add row below']")
    |> assert_has(".ProseMirror table tr", count: 3)
    |> refute_has(".ProseMirror table tr:nth-child(2)", text: "top")
    |> refute_has(".ProseMirror table tr:nth-child(2)", text: "bottom")
    |> assert_has(".ProseMirror table tr:last-child td:first-child", text: "bottom")
    # moving the last row up swaps it with the (blank) middle row
    |> click("button[aria-label='Row 3 handle']")
    |> click("button[aria-label='Move row up']")
    |> assert_has(".ProseMirror table tr:nth-child(2) td:first-child", text: "bottom")
    |> refute_has(".ProseMirror table tr:last-child", text: "top")
    |> refute_has(".ProseMirror table tr:last-child", text: "bottom")
    # deleting that now-last blank row leaves top/bottom adjacent again
    |> click("button[aria-label='Row 3 handle']")
    |> click("button[aria-label='Delete row']")
    |> assert_has(".ProseMirror table tr", count: 2)
    |> assert_has(".ProseMirror table tr:first-child th:first-child", text: "top")
    |> assert_has(".ProseMirror table tr:last-child td:first-child", text: "bottom")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form")

    post =
      ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, title: "A post with row handle edits")

    assert post.story =~ "top"
    assert post.story =~ "bottom"
  end

  test "a column's handle menu can add, move, and delete columns", %{conn: conn} do
    # Row 1 is the default header row, so its cells are <th>.
    conn
    |> start()
    |> click("button[aria-label='Insert table']")
    |> click(".ProseMirror table tr:first-child th:first-child")
    |> type(".ProseMirror", "left")
    |> click(".ProseMirror table tr:first-child th:last-child")
    |> type(".ProseMirror", "right")
    |> click("button[aria-label='Column 1 handle']")
    |> click("button[aria-label='Add column right']")
    |> assert_has(".ProseMirror table tr:first-child th", count: 3)
    |> click("button[aria-label='Column 3 handle']")
    |> click("button[aria-label='Move column left']")
    |> assert_has(".ProseMirror table tr:first-child th:nth-child(2) p", text: "right")
    |> click("button[aria-label='Column 3 handle']")
    |> click("button[aria-label='Delete column']")
    |> assert_has(".ProseMirror table tr:first-child th", count: 2)
    |> assert_has(".ProseMirror table tr:first-child th:first-child p", text: "left")
    |> assert_has(".ProseMirror table tr:first-child th:last-child p", text: "right")
  end

  test "the header row toggle converts the first row between header and regular cells", %{
    conn: conn
  } do
    conn
    |> start()
    |> click("button[aria-label='Insert table']")
    |> assert_has(".ProseMirror table th", count: 2)
    |> click("button[aria-label='Row 1 handle']")
    |> click("button[aria-label='Header row']")
    |> refute_has(".ProseMirror table th")
    |> assert_has(".ProseMirror table td", count: 4)
    |> click("button[aria-label='Row 1 handle']")
    |> click("button[aria-label='Header row']")
    |> assert_has(".ProseMirror table th", count: 2)
  end
end
