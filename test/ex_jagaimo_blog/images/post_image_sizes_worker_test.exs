defmodule ExJagaimoBlog.Images.PostImageSizesWorkerTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.PostImageSizesWorker

  setup do
    blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")
    post = insert(:post, blog: blog)
    attrs = %{user_id: post.user_id, blog_id: blog.id, post_id: post.id, type: "post_embed"}
    {:ok, image} = Images.create_image(attrs)
    %{image: image}
  end

  defp photo(width, height, suffix \\ ".jpg", orientation \\ 1) do
    {:ok, photo} = Image.new(width, height, color: [200, 60, 60])
    {:ok, photo} = Image.set_orientation(photo, orientation)
    {:ok, binary} = Image.write(photo, :memory, suffix: suffix)
    binary
  end

  # Runs the job on an upload, and returns what it stored: `{key suffix, width, height}`.
  defp stored_from(image, upload) do
    test = self()

    Process.put(:aws_request_fn, fn
      %{action: :assume_role}, _config ->
        credentials = %{access_key_id: "a", secret_access_key: "b", session_token: "c"}
        {:ok, %{body: Map.put(credentials, :expiration, "2026-01-01T00:00:00Z")}}

      %ExAws.Operation.S3{http_method: :get}, _config ->
        {:ok, %{body: upload}}

      %ExAws.Operation.S3{http_method: :put, path: key, body: body}, _config ->
        send(test, {:stored, key, body})
        {:ok, %{body: ""}}
    end)

    assert :ok = perform_job(PostImageSizesWorker, %{"image_id" => image.id})
    image |> collect([]) |> Enum.sort_by(&elem(&1, 1))
  end

  defp collect(image, stored) do
    receive do
      {:stored, key, body} ->
        {:ok, resized} = Image.open(body)
        suffix = String.replace_prefix(key, image.s3_key, "")
        collect(image, [{suffix, Image.width(resized), Image.height(resized)} | stored])
    after
      0 -> stored
    end
  end

  test "stores smaller copies of a large photo", %{image: image} do
    assert stored_from(image, photo(4000, 3000)) == [
             {"-640.webp", 640, 480},
             {"-1280.webp", 1280, 960},
             {"-1920.webp", 1920, 1440}
           ]

    assert Repo.reload!(image).variants == %{
             "640" => image.s3_key <> "-640.webp",
             "1280" => image.s3_key <> "-1280.webp",
             "1920" => image.s3_key <> "-1920.webp"
           }
  end

  test "turns a sideways photo the right way up", %{image: image} do
    assert [{"-640.webp", 640, 853} | _] = stored_from(image, photo(4000, 3000, ".jpg", 6))
  end

  test "never enlarges, and keeps the full width as the largest choice", %{image: image} do
    assert stored_from(image, photo(1000, 500)) == [
             {"-640.webp", 640, 320},
             {"-1000.webp", 1000, 500}
           ]
  end

  test "leaves small images and animations alone", %{image: image} do
    assert stored_from(image, photo(640, 300)) == []

    # Two frames that differ, as identical ones are saved as a single picture.
    {:ok, frames} = Image.new(800, 800, color: [200, 60, 60])
    {:ok, second} = Image.new(800, 400, color: [0, 60, 200])
    {:ok, frames} = Image.compose(frames, second)

    {:ok, frames} =
      Image.mutate(frames, &Vix.Vips.MutableImage.set(&1, "page-height", :gint, 400))

    {:ok, animation} = Image.write(frames, :memory, suffix: ".gif")
    assert stored_from(image, animation) == []
    assert Repo.reload!(image).variants == %{}
  end

  test "does nothing for a deleted image, and doesn't retry a broken one", %{image: image} do
    assert :ok = perform_job(PostImageSizesWorker, %{"image_id" => -1})

    Process.put(:aws_request_fn, fn
      %{action: :assume_role}, _config ->
        credentials = %{access_key_id: "a", secret_access_key: "b", session_token: "c"}
        {:ok, %{body: Map.put(credentials, :expiration, "2026-01-01T00:00:00Z")}}

      _get, _config ->
        {:ok, %{body: "not an image"}}
    end)

    assert {:cancel, _} = perform_job(PostImageSizesWorker, %{"image_id" => image.id})
  end
end
