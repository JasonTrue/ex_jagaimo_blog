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

  @doc """
  Lists images for a blog, optionally filtered by `:type` and/or `:post_id`.
  """
  def list_images_for(blog_id, opts \\ []) do
    Image
    |> where([i], i.blog_id == ^blog_id)
    |> maybe_filter(:type, opts[:type])
    |> maybe_filter(:post_id, opts[:post_id])
    |> Repo.all()
  end

  defp maybe_filter(query, _field, nil), do: query
  defp maybe_filter(query, field, value), do: where(query, [i], field(i, ^field) == ^value)
end
