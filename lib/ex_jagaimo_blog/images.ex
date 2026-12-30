defmodule ExJagaimoBlog.Images do
  @moduledoc """
  The Images context: uploaded images for blogs, posts, galleries, and
  author bios. See `ExJagaimoBlog.Images.Image`.
  """

  import Ecto.Query

  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.Images.Image
  alias ExJagaimoBlog.Images.Sts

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
    with {:ok, image} <- %Image{} |> Image.changeset(attrs) |> Repo.insert() do
      maybe_auto_activate(image)
    end
  end

  def update_image(%Image{} = image, attrs) do
    image
    |> Image.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Activates `image`. For `favicon` (at most one active per blog, enforced
  by a partial unique index) this also deactivates any other currently
  active favicon for the same blog, inside a transaction. Every other
  type (e.g. `hero`) allows 0..n active images, so activating one has no
  effect on its siblings.
  """
  def activate_image(%Image{type: "favicon"} = image) do
    Repo.transaction(fn ->
      Image
      |> where([i], i.blog_id == ^image.blog_id and i.type == "favicon" and i.id != ^image.id)
      |> Repo.update_all(set: [active: false])

      image
      |> Image.changeset(%{active: true})
      |> Repo.update!()
    end)
  end

  def activate_image(%Image{} = image) do
    image
    |> Image.changeset(%{active: true})
    |> Repo.update()
  end

  @doc "Deactivates `image`. Allowed for any type, including favicon."
  def deactivate_image(%Image{} = image) do
    image
    |> Image.changeset(%{active: false})
    |> Repo.update()
  end

  defp maybe_auto_activate(%Image{active: true} = image), do: {:ok, image}

  defp maybe_auto_activate(%Image{} = image) do
    case active_images_for(image.blog_id, image.type) do
      [] -> activate_image(image)
      [_ | _] -> {:ok, image}
    end
  end

  @doc """
  Deletes `image`'s underlying S3 object, then its DB row. The S3 delete
  happens first -- if it fails, the DB row is left untouched (so the
  delete is safely retriable, and never leaves an orphaned S3 object
  pointing at nothing).

  `request_fn` defaults to `config :ex_jagaimo_blog, :aws_request_fn`
  (itself defaulting to `ExAws.request/2`) rather than a literal default,
  so callers that can't pass it explicitly -- namely `ImageUploadLive`'s
  delete-confirmation click handler -- stay overridable in tests without
  making a real AWS call.
  """
  def delete_image(%Image{} = image, request_fn \\ default_request_fn()) do
    blog = Repo.get!(Blog, image.blog_id)

    with {:ok, _result} <- Sts.delete_object(blog, image.s3_key, request_fn) do
      Repo.delete(image)
    end
  end

  defp default_request_fn do
    Application.get_env(:ex_jagaimo_blog, :aws_request_fn, &ExAws.request/2)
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
  The currently active images for a blog/type -- 0 or 1 for `favicon`,
  0..n for every other type.
  """
  def active_images_for(blog_id, type) do
    Image
    |> where([i], i.blog_id == ^blog_id and i.type == ^type and i.active)
    |> order_by([i], desc: i.inserted_at)
    |> Repo.all()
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
