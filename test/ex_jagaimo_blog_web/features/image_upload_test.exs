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
    |> refute_has("button", text: "Cancel", timeout: 10_000)
    |> assert_has("img", count: 1)
    |> upload("Upload author_bio", @two)
    |> refute_has("button", text: "Cancel", timeout: 10_000)
    |> assert_has("img", count: 2)

    images = Images.list_images_for(blog.id, type: "author_bio")
    assert length(images) == 2
    assert Enum.uniq(Enum.map(images, & &1.gallery_id)) |> length() == 1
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
