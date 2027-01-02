defmodule ExJagaimoBlogWeb.Features.LinkEditingTest do
  @moduledoc """
  Real-browser smoke tests for inserting, editing, and removing a
  hyperlink in the TipTap story editor -- driven through an actual
  headless Chromium via `PhoenixTest.Playwright`, since the link
  toolbar's popover (`tiptap_editor.js`) is plain DOM/JS, not something a
  unit test can exercise.
  """
  use ExJagaimoBlogWeb.FeatureCase, async: true

  # /posts/new resolves its blog from the request Host header, so it needs
  # a real, resolvable alternate host, with the session cookie scoped to
  # match -- see ImageUploadTest's "insert an uploaded image" test for the
  # same setup, with the same reasoning.
  defp visit_new_post(conn, blog, user) do
    visit_blog_path(conn, blog, user, "/posts/new")
  end

  defp visit_blog_path(conn, blog, user, path) do
    blog_host = "#{blog.host}.localtest.me"
    token = ExJagaimoBlog.Accounts.generate_user_session_token(user)

    conn =
      PhoenixTest.Playwright.add_session_cookie(
        conn,
        [value: %{user_token: token}, domain: blog_host, path: "/"],
        ExJagaimoBlogWeb.Endpoint.session_options()
      )

    visit(conn, "http://#{blog_host}:4002#{path}")
  end

  test "an author can insert a link, edit its url, and the change persists", %{conn: conn} do
    user = insert(:user)
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)

    conn
    |> visit_new_post(blog, user)
    |> type(".ProseMirror", "Check out this amazing site.")
    |> press(".ProseMirror", "ControlOrMeta+a")
    |> click("button[aria-label='Insert link']")
    |> fill_in("Link URL", with: "https://example.com")
    |> click("button[aria-label='Save link']")
    # The editor takes focus back a frame later. Wait for that, or it can
    # redirect the text of a later fill_in into the story.
    |> assert_has(".ProseMirror-focused")
    |> assert_has("a[href='https://example.com']", text: "Check out this amazing site.")
    # Re-opening the same link (cursor still inside it after saving) shows
    # its current href, and saving a new one updates it in place rather
    # than inserting a second link.
    |> click("button[aria-label='Insert link']")
    |> fill_in("Link URL", with: "https://example.org")
    |> click("button[aria-label='Save link']")
    |> assert_has(".ProseMirror-focused")
    |> assert_has("a[href='https://example.org']", text: "Check out this amazing site.")
    |> refute_has("a[href='https://example.com']")
    |> fill_in("Title", with: "A post with an edited link")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form")

    post =
      ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, title: "A post with an edited link")

    assert post.story =~ ~s(href="https://example.org")
    refute post.story =~ "example.com"
  end

  test "an author can remove a link, leaving the text behind", %{conn: conn} do
    user = insert(:user)
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)

    conn
    |> visit_new_post(blog, user)
    |> type(".ProseMirror", "Check out this amazing site.")
    |> press(".ProseMirror", "ControlOrMeta+a")
    |> click("button[aria-label='Insert link']")
    |> fill_in("Link URL", with: "https://example.com")
    |> click("button[aria-label='Save link']")
    |> assert_has(".ProseMirror-focused")
    |> assert_has("a[href='https://example.com']")
    |> click("button[aria-label='Insert link']")
    |> click("button[aria-label='Remove link']")
    |> assert_has(".ProseMirror-focused")
    |> refute_has("a[href='https://example.com']")
    |> assert_has(".ProseMirror", text: "Check out this amazing site.")
    |> fill_in("Title", with: "A post with a removed link")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form")

    post =
      ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, title: "A post with a removed link")

    refute post.story =~ "<a "
    assert post.story =~ "Check out this amazing site."
  end

  test "a pre-existing link wrapping an image survives an untouched save", %{conn: conn} do
    user = insert(:user)
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)

    linked_image_story =
      ~s(<p>Look at this.</p><a href="https://full-size.example.com/photo.jpg">) <>
        ~s(<img src="https://cdn.example.com/photo-thumb.jpg"></a>)

    post =
      insert(:post,
        blog: blog,
        user: user,
        title: "A post with a linked image",
        story: linked_image_story
      )

    conn
    |> visit_blog_path(blog, user, "/posts/#{post.id}/edit")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form")

    reloaded = ExJagaimoBlog.Repo.get!(ExJagaimoBlog.Blogs.Post, post.id)
    assert reloaded.story =~ ~s(href="https://full-size.example.com/photo.jpg")
  end

  test "an author can add a link to an image via its own overlay button", %{conn: conn} do
    user = insert(:user)
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)

    post =
      insert(:post,
        blog: blog,
        user: user,
        title: "A post with an unlinked image",
        story: ~s(<img src="https://cdn.example.com/photo-thumb.jpg">)
      )

    conn
    |> visit_blog_path(blog, user, "/posts/#{post.id}/edit")
    |> click("button[aria-label='Edit image link']")
    |> fill_in("Image link URL", with: "https://full-size.example.com/photo.jpg")
    |> press("[aria-label='Image link URL']", "Enter")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form")

    reloaded = ExJagaimoBlog.Repo.get!(ExJagaimoBlog.Blogs.Post, post.id)
    assert reloaded.story =~ ~s(href="https://full-size.example.com/photo.jpg")
  end

  test "an author can remove a link from an image via its own overlay button", %{conn: conn} do
    user = insert(:user)
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)

    post =
      insert(:post,
        blog: blog,
        user: user,
        title: "A post with a linked image",
        story:
          ~s(<a href="https://full-size.example.com/photo.jpg">) <>
            ~s(<img src="https://cdn.example.com/photo-thumb.jpg"></a>)
      )

    conn
    |> visit_blog_path(blog, user, "/posts/#{post.id}/edit")
    |> click("button[aria-label='Edit image link']")
    |> assert_has("input[aria-label='Image link URL']")
    |> click("button[aria-label='Remove image link']")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form")

    reloaded = ExJagaimoBlog.Repo.get!(ExJagaimoBlog.Blogs.Post, post.id)
    refute reloaded.story =~ "<a "
    assert reloaded.story =~ "img"
  end
end
