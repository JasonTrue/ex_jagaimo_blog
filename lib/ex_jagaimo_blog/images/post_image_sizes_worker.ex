defmodule ExJagaimoBlog.Images.PostImageSizesWorker do
  @moduledoc """
  Stores smaller copies of a photo uploaded to a post, so that a phone doesn't
  have to download the original. See `ExJagaimoBlog.Images.srcsets/2`.

  Runs one at a time, because decoding a large photo takes a lot of memory.
  """

  use Oban.Worker, queue: :image_sizes, max_attempts: 5

  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.Sts
  alias ExJagaimoBlog.Repo
  alias Vix.Vips.Operation

  @widths [640, 1280, 1920]

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"image_id" => image_id}}) do
    case Repo.get(Images.Image, image_id) do
      nil -> :ok
      image -> store_copies(image, Repo.get!(Blog, image.blog_id), Images.default_request_fn())
    end
  end

  defp store_copies(image, blog, request_fn) do
    with {:ok, %{body: original}} <- Sts.get_object(blog, image.s3_key, request_fn),
         {:ok, widths} <- widths_for(original),
         {:ok, variants} <- store_each(widths, original, image, blog, request_fn),
         {:ok, _image} <- Images.put_variants(image, variants) do
      :ok
    end
  end

  # A resized animation would be a still picture, so those keep the original only.
  defp widths_for(original) do
    with {:ok, photo} <- Image.open(original),
         {:ok, {width, _height, _bands}} <- upright_shape(photo) do
      if Image.pages(photo) > 1 or width <= hd(@widths),
        do: {:ok, []},
        else: {:ok, Enum.filter(@widths, &(&1 < width)) ++ largest(width)}
    else
      {:error, reason} -> {:cancel, reason}
    end
  end

  defp largest(width), do: if(width < List.last(@widths), do: [width], else: [])

  defp upright_shape(photo) do
    with {:ok, {upright, _flags}} <- Image.autorotate(photo), do: {:ok, Image.shape(upright)}
  end

  defp store_each(widths, original, image, blog, request_fn) do
    Enum.reduce_while(widths, {:ok, %{}}, fn width, {:ok, variants} ->
      key = "#{image.s3_key}-#{width}.webp"

      with {:ok, webp} <- resize(original, width),
           {:ok, _result} <- Sts.put_object(blog, key, webp, request_fn) do
        {:cont, {:ok, Map.put(variants, to_string(width), key)}}
      else
        error -> {:halt, error}
      end
    end)
  end

  # Starting from the file each time lets libvips decode a large JPEG at a
  # fraction of its size. Colours become sRGB, as the copy has no profile, and
  # details such as where the photo was taken are left out.
  defp resize(original, width) do
    with {:ok, resized} <-
           Operation.thumbnail_buffer(original, width,
             height: 10_000_000,
             size: :VIPS_SIZE_DOWN,
             "output-profile": "srgb"
           ) do
      Image.write(resized, :memory, suffix: ".webp", quality: 80, strip_metadata: true)
    end
  end
end
