defmodule ExJagaimoBlogWeb.Features.VideoEmbedTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  alias ExJagaimoBlog.Repo.Migrations.EmbedVideosForYoutubeMarkers

  # It's loaded already if this test run has just migrated the database.
  Code.ensure_loaded?(EmbedVideosForYoutubeMarkers) ||
    Code.require_file("priv/repo/migrations/20270102170000_embed_videos_for_youtube_markers.exs")

  @video ~s([data-youtube-video] iframe[src="https://www.youtube-nocookie.com/embed/4-NKEJfnKTU"])

  setup %{conn: conn} do
    user = insert(:user, name: "Potato Fan")
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)
    host = "#{blog.host}.localtest.me"
    token = ExJagaimoBlog.Accounts.generate_user_session_token(user)

    {:ok, _} =
      PlaywrightEx.BrowserContext.route(
        conn.context_id,
        "https://www.youtube-nocookie.com/**",
        fn route, _request -> PlaywrightEx.Route.fulfill(route, status: 200, body: "A video") end,
        timeout: 5_000
      )

    conn =
      conn
      |> PhoenixTest.Playwright.add_session_cookie(
        [value: %{user_token: token}, domain: host, path: "/"],
        ExJagaimoBlogWeb.Endpoint.session_options()
      )
      |> visit("http://#{host}:4002/posts/new")
      |> assert_has(".ProseMirror")

    %{conn: conn, host: host}
  end

  defp paste(conn, text) do
    evaluate(conn, """
    (() => {
      const data = new DataTransfer()
      data.setData("text/plain", #{inspect(text)})
      const editor = document.querySelector(".ProseMirror")
      editor.focus()
      editor.dispatchEvent(
        new ClipboardEvent("paste", {clipboardData: data, bubbles: true, cancelable: true})
      )
    })()
    """)
  end

  test "a pasted YouTube address becomes a video, which survives editing again", ctx do
    conn =
      ctx.conn
      |> paste("https://www.youtube.com/watch?v=4-NKEJfnKTU&list=PL123")
      |> assert_has(".ProseMirror #{@video}")
      |> fill_in("Title", with: "Hanami")
      |> click("button.btn-soft", "Save")
      |> refute_has("#post-form")
      |> assert_has("article #{@video}")

    post = ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post, title: "Hanami")
    assert post.story =~ EmbedVideosForYoutubeMarkers.video("4-NKEJfnKTU")

    conn
    |> visit("http://#{ctx.host}:4002/posts/#{post.slug}/edit")
    |> assert_has(".ProseMirror #{@video}")
    |> fill_in("Title", with: "Hanami again")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form")

    assert ExJagaimoBlog.Repo.reload!(post).story == post.story
  end

  test "a YouTube address pasted into a sentence stays a link", ctx do
    ctx.conn
    |> type(".ProseMirror", "See ")
    |> paste("https://youtu.be/4-NKEJfnKTU")
    |> assert_has(".ProseMirror a[href='https://youtu.be/4-NKEJfnKTU']")
    |> refute_has(".ProseMirror iframe")
  end

  test "the toolbar inserts a video from any kind of YouTube address, and it can be removed",
       ctx do
    conn =
      ctx.conn
      |> click("button[aria-label='Insert YouTube video']")
      |> fill_in("YouTube address", with: "https://example.com/video")
      |> click("button", "Insert")
      |> assert_has("[role=alert]", text: "YouTube")
      |> refute_has(".ProseMirror iframe")
      |> fill_in("YouTube address", with: "youtu.be/4-NKEJfnKTU?si=abc&t=1m30s")
      |> click("button", "Insert")
      |> assert_has(
        ~s(.ProseMirror iframe[src="https://www.youtube-nocookie.com/embed/4-NKEJfnKTU?start=90"])
      )
      |> assert_has(".ProseMirror-focused")
      |> click(".ProseMirror [data-youtube-video]")
      |> assert_has(".ProseMirror-selectednode[data-youtube-video]")
      |> press(".ProseMirror", "Backspace")
      |> refute_has(".ProseMirror iframe")

    for address <- [
          "https://m.youtube.com/shorts/4-NKEJfnKTU",
          "https://www.youtube.com/live/4-NKEJfnKTU"
        ],
        reduce: conn do
      conn ->
        conn
        |> click("button[aria-label='Insert YouTube video']")
        |> fill_in("YouTube address", with: address)
        |> press("input[aria-label='YouTube address']", "Enter")
        |> assert_has(".ProseMirror #{@video}")
        |> click(".ProseMirror [data-youtube-video]")
        |> press(".ProseMirror", "Backspace")
        |> refute_has(".ProseMirror iframe")
    end
  end
end
