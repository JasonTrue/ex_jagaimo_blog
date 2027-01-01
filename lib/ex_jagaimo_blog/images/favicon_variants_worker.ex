defmodule ExJagaimoBlog.Images.FaviconVariantsWorker do
  @moduledoc """
  Generates every resized favicon variant (see
  `ExJagaimoBlog.Images.favicon_variant_sizes/0`) for a just-uploaded
  favicon image, in the background -- enqueued by
  `ExJagaimoBlog.Images.enqueue_favicon_variants/1` right after the
  original upload completes.

  Uploads go browser-to-S3 directly (a presigned url), so the original
  bytes never pass through this app except here: this worker downloads
  the original from S3, resizes it to each target size via `Image`
  (Vix/libvips), and uploads each resulting PNG back to S3 at its own
  derived key (`ExJagaimoBlog.Images.variant_key/2`).
  """

  use Oban.Worker, queue: :images, max_attempts: 5

  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.Sts
  alias ExJagaimoBlog.Repo

  # `Image` (bare, unaliased) below always refers to the `:image` hex
  # package (Vix/libvips) -- our own Ecto schema is referenced as
  # `Images.Image` throughout this module instead, to keep that name free.

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"image_id" => image_id}}) do
    case Repo.get(Images.Image, image_id) do
      # Already deleted (e.g. a retried job) -- nothing left to resize.
      nil -> :ok
      image -> generate_variants(image, default_request_fn())
    end
  end

  # Checks the current process's `:aws_request_fn` dictionary entry
  # first, then falls back to `config :ex_jagaimo_blog, :aws_request_fn`
  # (itself defaulting to `ExAws.request/2`) -- same rationale/convention
  # as `ExJagaimoBlog.Images.delete_image/2`'s own `default_request_fn/0`.
  # `perform/1` runs synchronously in the calling process under
  # `Oban.Testing.perform_job/2`, so an `async: true` test can scope its
  # fake to just its own process via `Process.put/2` instead of racing
  # other concurrently-running `async: true` tests over one global
  # `Application.env` key (confirmed: that race was real, and flaky --
  # see this PR).
  defp default_request_fn do
    Process.get(:aws_request_fn) ||
      Application.get_env(:ex_jagaimo_blog, :aws_request_fn, &ExAws.request/2)
  end

  defp generate_variants(%Images.Image{} = image, request_fn) do
    blog = Repo.get!(Blog, image.blog_id)

    with {:ok, %{body: original}} <- Sts.get_object(blog, image.s3_key, request_fn),
         {:ok, vimage} <- Image.open(original),
         {:ok, variants} <- put_every_variant(blog, image, vimage, request_fn) do
      with {:ok, _image} <- Images.put_variants(image, variants), do: :ok
    end
  end

  defp put_every_variant(blog, image, vimage, request_fn) do
    Enum.reduce_while(Images.favicon_variant_sizes(), {:ok, %{}}, fn size, {:ok, acc} ->
      case put_variant(blog, image, vimage, size, request_fn) do
        {:ok, key} -> {:cont, {:ok, Map.put(acc, to_string(size), key)}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp put_variant(blog, image, vimage, size, request_fn) do
    key = Images.variant_key(image, size)

    with {:ok, thumbnail} <- Image.thumbnail(vimage, "#{size}x#{size}", crop: :center),
         {:ok, png} <- Image.write(thumbnail, :memory, suffix: ".png"),
         {:ok, _result} <- Sts.put_object(blog, key, png, request_fn) do
      {:ok, key}
    end
  end
end
