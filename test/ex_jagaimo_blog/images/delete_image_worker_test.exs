defmodule ExJagaimoBlog.Images.DeleteImageWorkerTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.DeleteImageWorker
  alias ExJagaimoBlog.Images.Image

  setup do
    Application.put_env(:ex_jagaimo_blog, :aws_request_fn, fn _operation, _config_overrides ->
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

    on_exit(fn -> Application.delete_env(:ex_jagaimo_blog, :aws_request_fn) end)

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
