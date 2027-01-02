defmodule ExJagaimoBlogWeb.Features.ImageUploadTest do
  @moduledoc """
  Real-browser smoke tests for `ExJagaimoBlogWeb.ImageUploadLive`, driven
  through an actual headless Chromium via `PhoenixTest.Playwright` --
  unlike `ImageUploadLiveTest` (which seeds images directly through
  `ExJagaimoBlog.Images` and never drives a real file input), these
  exercise the real `<input type="file">` + `:external` S3 upload path
  end to end.
  """
  use ExJagaimoBlogWeb.FeatureCase, async: true

  alias ExJagaimoBlog.Images

  @one Path.expand("../../support/fixtures/images/one.png", __DIR__)
  @two Path.expand("../../support/fixtures/images/two.png", __DIR__)

  # The alt text field is rendered only for a persisted Image. A bare "img"
  # also matches an in-flight upload's preview, and "no Cancel button" is
  # also true before the upload's entry has rendered at all, so neither
  # proves that an upload finished.
  @saved_image "input[name^='alt_text[']"

  setup do
    Application.put_env(:ex_jagaimo_blog, :aws_request_fn, &fake_s3_request/2)
    on_exit(fn -> Application.delete_env(:ex_jagaimo_blog, :aws_request_fn) end)
    :ok
  end

  defp fake_s3_request(_operation, _config_overrides) do
    {:ok,
     %{
       body: %{
         access_key_id: "ASIAFAKE",
         secret_access_key: "fakesecret",
         session_token: "faketoken",
         expiration: "2026-01-01T00:00:00Z"
       }
     }}
  end

  test "an author can upload several author_bio images through the real file picker", %{
    conn: conn
  } do
    user = insert(:user)

    blog =
      insert(:blog,
        s3_bucket_name: "jagaimo-test-bucket",
        s3_auth_mode: "instance_profile",
        s3_region: "ap-northeast-1"
      )

    insert(:authorship, user: user, blog: blog)

    {:ok, _} =
      PlaywrightEx.BrowserContext.route(
        conn.context_id,
        "https://s3.*.amazonaws.com/jagaimo-test-bucket/**",
        fn route, _request ->
          PlaywrightEx.Route.fulfill(route,
            status: 200,
            headers: %{
              "access-control-allow-origin" => "*",
              "access-control-allow-methods" => "PUT, OPTIONS",
              "access-control-allow-headers" => "*"
            }
          )
        end,
        timeout: 10_000
      )

    conn
    |> log_in_user(user)
    |> visit(~p"/users/settings")
    |> assert_has(".phx-connected", timeout: 10_000)
    |> upload("Upload author_bio", @one)
    |> assert_has(@saved_image, count: 1, timeout: 20_000)
    |> refute_has("button", text: "Cancel")
    |> upload("Upload author_bio", @two)
    |> assert_has(@saved_image, count: 2, timeout: 45_000)
    |> refute_has("button", text: "Cancel")

    images = Images.list_images_for(blog.id, type: "author_bio")
    assert length(images) == 2
    assert Enum.uniq(Enum.map(images, & &1.gallery_id)) |> length() == 1
  end

  # Returns the blog, its url for a new post, and a conn logged in there,
  # with S3 mocked.
  defp new_post_page(conn) do
    user = insert(:user)

    # /posts/new resolves its blog from the request Host header, so this
    # (unlike /users/settings or /blogs/:id/edit, which the other tests in
    # this file visit) needs a real, resolvable alternate host -- see
    # ExJagaimoBlogWeb.Helpers.BlogHelper.maybe_set_blog/1 and this app's
    # ".localtest.me" domain_opts (a public wildcard DNS entry that always
    # resolves to 127.0.0.1). It's a fixed string, not the usual
    # Faker-random host, because it also has to be in config/test.exs's
    # check_origin allowlist for the embedded LiveView's socket connection
    # to be accepted (see that config's comment for why it's a static list
    # rather than the DB-backed MFA prod uses).
    blog =
      insert(:blog,
        host: "post-embed-test.example.com",
        s3_bucket_name: "jagaimo-test-bucket-post-embed",
        s3_auth_mode: "instance_profile",
        s3_region: "ap-northeast-1"
      )

    insert(:authorship, user: user, blog: blog)

    {:ok, _} =
      PlaywrightEx.BrowserContext.route(
        conn.context_id,
        # Path-style (ExAws' presigned PUT target) and virtual-hosted-style
        # (Images.public_url/2's GET target, fetched when the browser
        # loads the inserted <img>) use different URL shapes for the same
        # bucket -- match both with one broad glob.
        "https://*.amazonaws.com/**",
        fn route, request ->
          # GET is the browser fetching the <img src> to actually display
          # it once inserted into the editor -- answering with a real PNG
          # (not just a bare 200) matters here specifically because
          # tiptap-image-plus's NodeView wraps the <img> in a
          # `width: fit-content` container, which collapses to 0x0 (and
          # so counts as not-visible to Playwright) for an image that
          # fails to decode.
          case request.method do
            "GET" ->
              PlaywrightEx.Route.fulfill(route,
                status: 200,
                content_type: "image/png",
                body: File.read!(@one)
              )

            _ ->
              PlaywrightEx.Route.fulfill(route,
                status: 200,
                headers: %{
                  "access-control-allow-origin" => "*",
                  "access-control-allow-methods" => "PUT, OPTIONS",
                  "access-control-allow-headers" => "*"
                }
              )
          end
        end,
        timeout: 10_000
      )

    # The session cookie has to be scoped to that same host explicitly,
    # rather than through FeatureCase.log_in_user/2's default (the fixed
    # base_url host), or the browser won't send it here.
    blog_host = "#{blog.host}.localtest.me"
    token = ExJagaimoBlog.Accounts.generate_user_session_token(user)

    conn =
      PhoenixTest.Playwright.add_session_cookie(
        conn,
        [value: %{user_token: token}, domain: blog_host, path: "/"],
        ExJagaimoBlogWeb.Endpoint.session_options()
      )

    {blog, "http://#{blog_host}:4002/posts/new", conn}
  end

  test "an author can insert an uploaded image into a brand-new, not-yet-saved post", %{
    conn: conn
  } do
    {blog, url, conn} = new_post_page(conn)

    conn
    |> visit(url)
    |> assert_has("button[aria-label='Insert image']")
    # Driving the hidden file input directly, same as a real OS file picker
    # resolving after a click on the editor's "Insert image" toolbar
    # button would -- Playwright/headless Chromium can't interact with a
    # real native file dialog, so this is the standard way to test a
    # click-to-upload flow regardless of what opens the picker.
    |> upload("Upload post_embed", @one)
    # No manual "insert" step anymore: handle_progress/3 pushes an
    # "image-ready" event once the Image row actually exists, and
    # tiptap_editor.js inserts it immediately. ".image-plus-img" (not a
    # generic "img") because tiptap-image-plus's custom NodeView marks the
    # *wrapper* div, not the <img> itself, as ProseMirror's selected node.
    |> assert_has("img.image-plus-img", timeout: 30_000)
    # The "Edit alt text" control (floating at the image's lower-right,
    # not a toolbar button -- see tiptap_editor.js's buildAltTextEditor)
    # is always shown, regardless of whether the image is selected.
    # Clicking it reveals a multiline textarea (not a native prompt(), so
    # this and real end users can both drive it without a blocking
    # dialog); Control/Cmd+Enter commits the new alt text onto that
    # imagePlus node (plain Enter inserts a newline instead, since it's
    # multiline).
    |> click("button[aria-label='Edit alt text']")
    |> fill_in("Image alt text", with: "A lighthouse at sunset")
    |> press("[aria-label='Image alt text']", "ControlOrMeta+Enter")

    conn
    |> fill_in("Title", with: "A post with an embedded image")
    |> click("button.btn-soft", "Save")
    |> refute_has("#post-form")

    post =
      ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post,
        title: "A post with an embedded image"
      )

    assert post.story =~ "<img"
    assert post.story =~ "A lighthouse at sunset"

    assert [image] = Images.list_images_for(blog.id, type: "post_embed")
    assert post.story =~ image.s3_key
  end

  test "images added to a published post are stored separately", %{conn: conn} do
    {blog, url, conn} = new_post_page(conn)
    post = insert(:post, blog: blog, slug: "already-published")

    conn
    |> visit(URI.merge(url, "/posts/already-published/edit") |> to_string())
    |> assert_has("button[aria-label='Insert image']")
    |> upload("Upload post_embed", @one)
    |> assert_has("img.image-plus-img", count: 1, timeout: 30_000)
    |> upload("Upload post_embed", @two)
    |> assert_has("img.image-plus-img", count: 2, timeout: 30_000)
    |> click("button.btn-soft", "Save")
    |> assert_has("h1", text: post.title)

    keys = blog.id |> Images.list_images_for(type: "post_embed") |> Enum.map(& &1.s3_key)
    assert [_, _] = Enum.uniq(keys)

    story = ExJagaimoBlog.Blogs.get_post!(post.id).story
    for key <- keys, do: assert(story =~ key)
  end

  # Holds each connected ImageUploadLive mount for this blog until it's sent
  # :continue, so a test can act while the page isn't connected yet.
  defp hold_upload_connection(blog) do
    test_pid = self()
    id = "hold-upload-#{blog.id}"

    :telemetry.attach(
      id,
      [:phoenix, :live_view, :mount, :start],
      fn _event, _measurements, metadata, _config ->
        if metadata.socket.view == ExJagaimoBlogWeb.ImageUploadLive and
             Phoenix.LiveView.connected?(metadata.socket) and
             metadata.session["blog_id"] == blog.id do
          send(test_pid, {:connecting, self()})

          receive do
            :continue -> :ok
          after
            20_000 -> :ok
          end
        end
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
  end

  test "an image picked before the editor has connected is still inserted", %{conn: conn} do
    {blog, url, conn} = new_post_page(conn)
    hold_upload_connection(blog)

    conn =
      conn
      |> visit(url)
      |> assert_has("button[aria-label='Insert image']")

    assert_receive {:connecting, live_view}, 10_000
    conn = upload(conn, "Upload post_embed", @one)
    send(live_view, :continue)

    assert_has(conn, "img.image-plus-img", timeout: 10_000)
  end

  test "every image picked before the page has connected is uploaded", %{conn: conn} do
    {blog, url, conn} = new_post_page(conn)
    hold_upload_connection(blog)
    conn = visit(conn, URI.merge(url, "/users/settings") |> to_string())

    assert_receive {:connecting, live_view}, 10_000

    conn =
      conn
      |> upload("Upload author_bio", @one)
      |> upload("Upload author_bio", @two)

    send(live_view, :continue)

    assert_has(conn, @saved_image, count: 2, timeout: 10_000)
  end

  test "an image picked while the connection is down is uploaded once it's back", %{conn: conn} do
    {_blog, url, conn} = new_post_page(conn)

    conn
    |> visit(url)
    |> assert_has("body[data-post-embed-upload-ready]")
    |> evaluate("new Promise(resolve => window.liveSocket.disconnect(resolve))")
    |> upload("Upload post_embed", @one)
    |> evaluate("window.liveSocket.connect()")
    |> assert_has("img.image-plus-img", timeout: 10_000)
  end

  # Checks the editor's images, in order, by the file each came from.
  defp assert_editor_images(conn, names) do
    conn
    |> assert_has("img.image-plus-img", count: length(names), timeout: 10_000)
    |> evaluate(
      """
      [...document.querySelectorAll(".ProseMirror img.image-plus-img")]
        .map(img => window.uploadedNames[new URL(img.src).pathname.split("/").pop()])
      """,
      &assert(&1 == names)
    )
  end

  # Records which file went to which key. Holds back files whose name is in
  # `slow`, so that later files finish first.
  defp track_uploads(conn, slow \\ []) do
    evaluate(conn, """
    (() => {
      window.uploadedNames = {}
      const {open, send} = XMLHttpRequest.prototype
      XMLHttpRequest.prototype.open = function(method, url, ...rest) {
        this.uploadKey = new URL(url, location).pathname.split("/").pop()
        return open.call(this, method, url, ...rest)
      }
      XMLHttpRequest.prototype.send = function(file) {
        if (!(file instanceof File)) return send.call(this, file)
        window.uploadedNames[this.uploadKey] = file.name
        setTimeout(() => send.call(this, file), #{Jason.encode!(slow)}.includes(file.name) ? 1000 : 0)
      }
    })()
    """)
  end

  defp open_editor(conn) do
    {_blog, url, conn} = new_post_page(conn)

    conn
    |> visit(url)
    |> assert_has("body[data-post-embed-upload-ready]")
  end

  test "images picked one after another all stay in the editor", %{conn: conn} do
    conn
    |> open_editor()
    |> track_uploads()
    |> upload("Upload post_embed", @one)
    |> assert_editor_images(["one.png"])
    |> upload("Upload post_embed", @two)
    |> assert_editor_images(["one.png", "two.png"])
  end

  test "images picked together keep their order, even if a later one finishes first", %{
    conn: conn
  } do
    conn
    |> open_editor()
    |> track_uploads(["one.png"])
    |> PhoenixTest.Playwright.upload(nil, "Upload post_embed", [@one, @two], exact: true)
    |> assert_editor_images(["one.png", "two.png"])
  end

  test "images pasted one after another all stay in the editor", %{conn: conn} do
    paste = fn conn, name ->
      evaluate(conn, """
      (() => {
        const data = new DataTransfer()
        data.items.add(new File(["x"], "#{name}", {type: "image/png"}))
        document.querySelector(".ProseMirror").dispatchEvent(
          new ClipboardEvent("paste", {clipboardData: data, bubbles: true, cancelable: true})
        )
      })()
      """)
    end

    conn
    |> open_editor()
    |> track_uploads()
    |> paste.("one.png")
    |> assert_editor_images(["one.png"])
    |> paste.("two.png")
    |> assert_editor_images(["one.png", "two.png"])
  end

  test "picking an image while another is deliberately selected replaces it", %{conn: conn} do
    conn
    |> open_editor()
    |> track_uploads()
    |> upload("Upload post_embed", @one)
    |> assert_editor_images(["one.png"])
    |> click(".ProseMirror > p")
    |> type(".ProseMirror > p", "Some text")
    |> click("img.image-plus-img")
    |> assert_has(".ProseMirror-selectednode")
    |> upload("Upload post_embed", @two)
    |> assert_has("img.image-plus-img[src*='amazonaws']", timeout: 10_000)
    |> evaluate("new Promise(resolve => setTimeout(resolve, 1000))")
    |> assert_editor_images(["two.png"])
  end

  test "activating a favicon in the browser deactivates the previously active one", %{
    conn: conn
  } do
    user = insert(:user)
    blog = insert(:blog)
    insert(:authorship, user: user, blog: blog)

    {:ok, first} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

    {:ok, second} =
      Images.create_image(%{
        user_id: user.id,
        blog_id: blog.id,
        type: "favicon",
        uuid: Ecto.UUID.generate()
      })

    assert [%{id: id}] = Images.active_images_for(blog.id, "favicon")
    assert id == first.id

    conn
    |> log_in_user(user)
    |> visit(~p"/blogs/#{blog}/edit")
    |> click(".tab", "Appearance")
    |> assert_has(".phx-connected #image-upload-form-#{blog.id}-favicon", timeout: 10_000)
    |> click("input[type='radio'][phx-value-id='#{second.id}']")
    # The click alone doesn't set this attribute; the server's reply does.
    |> assert_has("input[type='radio'][phx-value-id='#{second.id}'][checked]")

    assert [%{id: id}] = Images.active_images_for(blog.id, "favicon")
    assert id == second.id
  end
end
