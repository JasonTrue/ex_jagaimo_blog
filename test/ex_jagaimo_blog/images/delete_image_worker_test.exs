defmodule ExJagaimoBlog.Images.DeleteImageWorkerTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.DeleteImageWorker
  alias ExJagaimoBlog.Images.Image

  # Process-scoped (not `Application.put_env/3`): `perform_job/2` runs
  # `DeleteImageWorker.perform/1` synchronously in this test's own
  # process, and under `async: true` a global config key races with
  # every other async test doing the same -- confirmed this actually
  # happened (this test's fake getting called from
  # FaviconVariantsWorkerTest, and vice versa). Process dictionary
  # entries are private to this process and vanish with it, so no
  # `on_exit` cleanup is needed either.
  setup do
    Process.put(:aws_request_fn, fn _operation, _config_overrides ->
      {:ok,
       %{
         body: %{
           access_key_id: "ASIAFAKE",
           secret_access_key: "fakesecret",
           session_token: "faketoken",
           expiration: "2026-01-01T00:00:00Z"
         }
       }}
    end)

    :ok
  end

  test "deletes the image's S3 object and DB row" do
    user = insert(:user)
    blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")

    {:ok, image} =
      Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "post_embed"})

    assert :ok = perform_job(DeleteImageWorker, %{"image_id" => image.id})
    refute Repo.get(Image, image.id)
  end

  test "is a no-op when the image was already deleted" do
    assert :ok = perform_job(DeleteImageWorker, %{"image_id" => -1})
  end
end
