defmodule ExJagaimoBlogWeb.Features.TagEditingTest do
  @moduledoc """
  Real-browser smoke test for the live tag editor (`TagEditorLive`) on
  the post form -- typing a name, picking an autocomplete suggestion, and
  removing a tag, driven through an actual headless Chromium via
  `PhoenixTest.Playwright`, since the live suggest/add/remove interaction
  is a LiveView socket round-trip a unit test's `live_isolated/3` can
  exercise, but not the real one-tag-at-a-time UX end to end through the
  surrounding plain `<form>` it feeds.
  """
  use ExJagaimoBlogWeb.FeatureCase, async: true

  # /posts/new resolves its blog from the request Host header, so it needs
  # a real, resolvable alternate host -- same setup as LinkEditingTest's
  # and ImageUploadTest's "insert an uploaded image" test, same reasoning.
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

  test "an author can add tags live (typed and via suggestion), remove one, and save", %{
    conn: conn
  } do
    user = insert(:user)
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)

    # Not used by this blog's posts at all -- proves a tag doesn't need
    # to already exist on the current blog to be suggested or added.
    insert(:tag, name: "Travel")

    conn
    |> visit_new_post(blog, user)
    |> fill_in("Title", with: "A trip report")
    |> type(".ProseMirror", "We went somewhere nice.")
    # Tags entered before the tag editor has connected are lost.
    |> assert_has(".phx-connected #tag-editor-form")
    |> fill_in("Add a tag", with: "Food")
    |> press("#tag-editor-input", "Enter")
    |> assert_has(".badge-warning", text: "Food")
    |> fill_in("Add a tag", with: "trav")
    |> assert_has("ul.menu button", text: "Travel")
    |> click("ul.menu button", "Travel")
    |> assert_has(".badge-warning", text: "Travel")
    |> click("button[aria-label='Remove Food']")
    |> refute_has(".badge-warning", text: "Food")
    |> assert_has(".badge-warning", text: "Travel")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form")

    post =
      ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, title: "A trip report")
      |> ExJagaimoBlog.Repo.preload(:tags)

    assert Enum.map(post.tags, & &1.name) == ["Travel"]
  end
end
