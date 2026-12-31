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
    |> refute_has("button", text: "Cancel", timeout: 20_000)
    |> assert_has("img", count: 1)
    |> upload("Upload author_bio", @two)
    |> refute_has("button", text: "Cancel", timeout: 20_000)
    |> assert_has("img", count: 2)

    images = Images.list_images_for(blog.id, type: "author_bio")
    assert length(images) == 2
    assert Enum.uniq(Enum.map(images, & &1.gallery_id)) |> length() == 1
  end

  test "an author can insert an uploaded image into a brand-new, not-yet-saved post", %{
    conn: conn
  } do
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

    conn
    |> visit("http://#{blog_host}:4002/posts/new")
    |> assert_has(".phx-connected", timeout: 10_000)
    |> upload("Upload post_embed", @one)
    # The real upload (presign -> mocked S3 PUT -> progress over the
    # LiveView socket) only shows up here once the Image row actually
    # exists -- unlike an `<img>` count, which Tiptap/ProseMirror's own
    # cursor-positioning "separator" image would satisfy even with zero
    # uploads.
    |> assert_has("button", text: "Insert into post", timeout: 20_000)
    |> click("button", "Insert into post")
    |> fill_in("Title", with: "A post with an embedded image")
    |> click("button.btn-soft", "Save")

    post =
      ExJagaimoBlog.Repo.get_by!(ExJagaimoBlog.Blogs.Post,
        title: "A post with an embedded image"
      )

    assert post.story =~ "<img"

    assert [image] = Images.list_images_for(blog.id, type: "post_embed")
    assert post.story =~ image.s3_key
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
    |> assert_has(".phx-connected", timeout: 10_000)
    |> click("input[type='radio'][phx-value-id='#{second.id}']")

    assert [%{id: id}] = Images.active_images_for(blog.id, "favicon")
    assert id == second.id
  end
end
