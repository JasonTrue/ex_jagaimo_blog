defmodule ExJagaimoBlogWeb.Features.PostFormTest do
  @moduledoc """
  Real-browser tests for the post form's own script (`post_editor.js`):
  copying the AI summary into the Summary box, the unsaved-changes warning,
  and autosave.
  """
  use ExJagaimoBlogWeb.FeatureCase, async: true

  alias ExJagaimoBlog.SocialCards

  setup %{conn: conn} do
    # The name is a link in the nav bar, so a random one like "General Kilback"
    # can match a link these tests look for by its text, such as "Back".
    user = insert(:user, name: "Potato Fan")
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)
    post = insert(:post, blog: blog, user: user, slug: "a-post", title: "A post")

    post
    |> Ecto.Changeset.change(
      generated_summary: "An AI summary.",
      generated_summary_digest: SocialCards.content_digest(post)
    )
    |> ExJagaimoBlog.Repo.update!()

    host = "#{blog.host}.localtest.me"
    token = ExJagaimoBlog.Accounts.generate_user_session_token(user)

    conn =
      PhoenixTest.Playwright.add_session_cookie(
        conn,
        [value: %{user_token: token}, domain: host, path: "/"],
        ExJagaimoBlogWeb.Endpoint.session_options()
      )

    %{conn: visit(conn, "http://#{host}:4002/posts/#{post.slug}/edit"), post: post}
  end

  test "an author can start from the AI summary and make it their own", %{conn: conn, post: post} do
    conn
    |> assert_has("#generated-summary", text: "An AI summary.")
    |> click("#generated-summary button", "Use this text")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form")

    assert ExJagaimoBlog.Blogs.get_post!(post.id).summary == "An AI summary."
  end

  test "leaving with an unsaved summary shows the warning", %{conn: conn} do
    conn
    |> refute_has("#unsaved-changes-modal[open]")
    |> click("#generated-summary button", "Use this text")
    |> click("a", "Back")
    |> assert_has("#unsaved-changes-modal[open]")
    |> click("#unsaved-changes-modal button", "Continue editing")
    |> refute_has("#unsaved-changes-modal[open]")
    |> assert_has("#post-form")
  end

  test "leaving with an unsaved title or tag shows the warning", %{conn: conn} do
    conn
    |> fill_in("Title", with: "Changed")
    |> click("a", "Back")
    |> assert_has("#unsaved-changes-modal[open]")
    |> click("#unsaved-changes-modal button", "Continue editing")
    |> fill_in("Title", with: "A post")
    # Tags entered before the tag editor has connected are lost.
    |> assert_has(".phx-connected #tag-editor-form")
    |> fill_in("Add a tag", with: "Food")
    |> press("#tag-editor-input", "Enter")
    |> assert_has(".badge-warning", text: "Food")
    |> click("a", "Back")
    |> assert_has("#unsaved-changes-modal[open]")
  end

  test "an unsaved edit to a published post is kept for later, and can be reverted", %{
    conn: conn,
    post: post
  } do
    conn = type(conn, ".ProseMirror", "Added text. ")
    assert autosaved_title(post, "Added text.") == "A post"
    assert ExJagaimoBlog.Repo.reload!(post).story == post.story

    conn =
      conn
      |> evaluate("window.onbeforeunload = null; window.location.reload()")
      |> assert_has("#unsaved-changes-notice")
      |> assert_has(".ProseMirror", text: "Added text.")
      |> click("#unsaved-changes-notice a", "Discard them")
      |> refute_has("#unsaved-changes-notice")
      |> refute_has(".ProseMirror", text: "Added text.")
      |> type(".ProseMirror", "More text. ")

    assert autosaved_title(post, "More text.") == "A post"

    conn
    |> click("a", "Back")
    |> click("#unsaved-changes-modal button", "Revert changes")
    |> refute_has("#post-form")
    |> visit("http://post-embed-test.example.com.localtest.me:4002/posts/#{post.slug}/edit")
    |> assert_has(".ProseMirror")
    |> refute_has("#unsaved-changes-notice")
    |> refute_has(".ProseMirror", text: "More text.")
  end

  # Autosave is debounced and leaves nothing on the page to wait for.
  test "a new post's address comes from its final title, not the first autosave", %{
    conn: conn,
    post: post
  } do
    conn =
      conn
      |> evaluate("window.location.href = '/posts/new'")
      |> assert_has("h1", text: "New post")
      |> fill_in("Title", with: "My")
      |> type(".ProseMirror", "We went to Kyoto.")

    draft =
      ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, blog_id: post.blog_id, status: "draft")

    assert autosaved_title(draft, "Kyoto") == "My"

    conn
    |> fill_in("Title", with: "My trip to Kyoto")
    |> click("button.btn-soft", "Save")
    |> assert_has("h1", text: "My trip to Kyoto")

    saved = ExJagaimoBlog.Blogs.get_post!(draft.id)
    assert saved.title == "My trip to Kyoto"
    assert saved.slug == "my-trip-to-kyoto"
  end

  test "previewing a draft saves it first, so the newest text is shown", %{conn: conn, post: post} do
    conn =
      conn
      |> evaluate("window.location.href = '/posts/new'")
      |> assert_has("h1", text: "New post")
      |> fill_in("Title", with: "Nearly there")
      |> type(".ProseMirror", "Just typed.")
      # Following the new tab isn't supported, so open the preview in this one.
      |> evaluate("window.open = () => window")
      |> click("a", "Preview")
      |> assert_has("h1", text: "Nearly there")
      |> assert_has("article", text: "Just typed.")

    draft =
      ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, blog_id: post.blog_id, status: "draft")

    assert draft.title == "Nearly there"
    click(conn, "a", "Edit")
  end

  test "saving waits for an autosave that's still being sent", %{conn: conn, post: post} do
    conn
    |> evaluate("""
      const send = window.fetch
      window.fetch = async (...args) => {
        sessionStorage.autosaves = (sessionStorage.autosaves || "") + "sent "
        await new Promise(resolve => setTimeout(resolve, 4000))
        const response = await send(...args)
        sessionStorage.autosaves += "stored"
        return response
      }
    """)
    |> type(".ProseMirror", "First. ")
    |> evaluate(wait_for_autosave())
    |> type(".ProseMirror", "Second. ")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form", timeout: 10_000)
    |> evaluate("sessionStorage.autosaves", &assert(&1 == "sent stored"))

    post = ExJagaimoBlog.Repo.reload!(post)
    assert post.story =~ "Second."
    assert %{saved: true, story: story} = post |> ExJagaimoBlog.Blogs.PostHistory.list() |> hd()
    assert story == post.story
  end

  test "saving doesn't wait forever for an autosave", %{conn: conn, post: post} do
    conn
    |> evaluate("""
      window.fetch = () => {
        sessionStorage.autosaves = "sent"
        return new Promise(() => {})
      }
    """)
    |> type(".ProseMirror", "First. ")
    |> evaluate(wait_for_autosave())
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form", timeout: 10_000)

    assert ExJagaimoBlog.Repo.reload!(post).story =~ "First."
  end

  defp wait_for_autosave do
    """
    new Promise(resolve => {
      const timer = setInterval(() => {
        if (!sessionStorage.autosaves) return
        clearInterval(timer)
        resolve()
      }, 50)
    })
    """
  end

  defp autosaved_title(post, text, attempts \\ 100) do
    saved = post |> ExJagaimoBlog.Blogs.PostHistory.list() |> List.first()

    cond do
      saved && (saved.story || "") =~ text ->
        saved.title

      attempts == 0 ->
        flunk("the story was never autosaved")

      true ->
        Process.sleep(100)
        autosaved_title(post, text, attempts - 1)
    end
  end

  test "an author can bring back an earlier version", %{conn: conn, post: post} do
    {:ok, _} =
      ExJagaimoBlog.Blogs.update_post(post, %{"title" => "Oops", "story" => "<p>Gone</p>"})

    conn
    |> click("#post-form a", "History")
    |> assert_has("li", text: "Current version")
    |> click("main li a", "A post")
    |> click("a", "Restore this version")
    |> assert_has("h1", text: "A post")

    assert ExJagaimoBlog.Repo.reload!(post).story == post.story
  end
end
