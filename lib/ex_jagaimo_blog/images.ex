defmodule ExJagaimoBlog.Images do
  @moduledoc """
  The Images context: uploaded images for blogs, posts, galleries, and
  author bios. See `ExJagaimoBlog.Images.Image`.
  """

  import Ecto.Query

  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.Images.Image

  @doc """
  The S3 key an image should be stored at:
  `uploads/${user_id}/${blog_id}/${type}/${slug_or_uuid}` (no leading slash,
  the normal S3 key convention) -- `slug_or_uuid` is the owning Post/Gallery's
  slug when one is available, otherwise a freshly generated uuid (renaming
  once a slug exists later is deferred).
  """
  def path_for(user_id, blog_id, type, slug_or_uuid) do
    "uploads/#{user_id}/#{blog_id}/#{type}/#{slug_or_uuid}"
  end

  def create_image(attrs) do
    %Image{}
    |> Image.changeset(attrs)
    |> Repo.insert()
  end

  def update_image(%Image{} = image, attrs) do
    image
    |> Image.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Lists images for a blog, optionally filtered by `:type` and/or `:post_id`,
  most recently uploaded first.
  """
  def list_images_for(blog_id, opts \\ []) do
    Image
    |> where([i], i.blog_id == ^blog_id)
    |> maybe_filter(:type, opts[:type])
    |> maybe_filter(:post_id, opts[:post_id])
    |> order_by([i], desc: i.inserted_at)
    |> Repo.all()
  end

  @doc """
  The most recently uploaded image for a blog/type, or `nil` if there
  isn't one yet.
  """
  def latest_image_for(blog_id, type) do
    blog_id |> list_images_for(type: type) |> List.first()
  end

  @doc """
  The public url an uploaded image is reachable at: `blog`'s
  `image_cdn_url_pattern` with `{key}` substituted for the image's
  `s3_key`, or a plain virtual-hosted-style S3 url when no pattern is
  configured.
  """
  def public_url(%Image{s3_key: key} = image, %{image_cdn_url_pattern: pattern} = blog)
      when is_binary(pattern) do
    # A pattern without a {key} placeholder (e.g. a bare bucket hostname)
    # can never produce a valid per-image url, and using it as-is renders as
    # a broken same-origin-relative <img src> -- treat that the same as
    # "not configured" rather than returning it unchanged.
    if String.contains?(pattern, "{key}") do
      String.replace(pattern, "{key}", key)
    else
      s3_url(image, blog)
    end
  end

  def public_url(%Image{} = image, blog), do: s3_url(image, blog)

  defp s3_url(%Image{s3_key: key}, %{s3_bucket_name: bucket, s3_region: region}) do
    "https://#{bucket}.s3.#{region}.amazonaws.com/#{key}"
  end

  defp maybe_filter(query, _field, nil), do: query
  defp maybe_filter(query, field, value), do: where(query, [i], field(i, ^field) == ^value)
end
