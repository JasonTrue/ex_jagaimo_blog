defmodule ExJagaimoBlog.Images.FaviconVariantsWorkerTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.FaviconVariantsWorker
  alias ExJagaimoBlog.Images.Image

  # A tiny real PNG (1x1, transparent) -- needs to be real image bytes
  # since the worker actually decodes and resizes it via libvips, not
  # just a stand-in blob.
  @png_1x1 Base.decode64!(
             "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
           )

  defp fake_s3(get_response \\ {:ok, %{body: @png_1x1}}) do
    fn operation, _config_overrides ->
      case operation do
        %{action: :assume_role} ->
          {:ok,
           %{
             body: %{
               access_key_id: "ASIAFAKE",
               secret_access_key: "fakesecret",
               session_token: "faketoken",
               expiration: "2026-01-01T00:00:00Z"
             }
           }}

        %ExAws.Operation.S3{http_method: :get} ->
          get_response

        %ExAws.Operation.S3{http_method: :put} ->
          {:ok, %{body: ""}}
      end
    end
  end

  # Process-scoped (not `Application.put_env/3`): `perform_job/2` runs
  # `FaviconVariantsWorker.perform/1` synchronously in this test's own
  # process, and under `async: true` a global config key races with
  # every other async test doing the same -- confirmed this actually
  # happened (this test's fake getting called from
  # DeleteImageWorkerTest, and vice versa). Process dictionary entries
  # are private to this process and vanish with it, so no `on_exit`
  # cleanup is needed either.
  setup do
    Process.put(:aws_request_fn, fake_s3())
    :ok
  end

  test "downloads the original, generates every favicon size, and persists their keys" do
    user = insert(:user)
    blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")

    {:ok, image} =
      Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

    assert :ok = perform_job(FaviconVariantsWorker, %{"image_id" => image.id})

    updated = Repo.get!(Image, image.id)

    for size <- Images.favicon_variant_sizes() do
      assert updated.variants[to_string(size)] == Images.variant_key(image, size)
    end
  end

  test "is a no-op when the image was already deleted" do
    assert :ok = perform_job(FaviconVariantsWorker, %{"image_id" => -1})
  end

  test "fails the job (for Oban to retry) when downloading the original fails" do
    user = insert(:user)
    blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")

    {:ok, image} =
      Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

    Process.put(:aws_request_fn, fake_s3({:error, {:http_error, 404, "not found"}}))

    assert {:error, _reason} = perform_job(FaviconVariantsWorker, %{"image_id" => image.id})
    assert Repo.get!(Image, image.id).variants == %{}
  end
end
