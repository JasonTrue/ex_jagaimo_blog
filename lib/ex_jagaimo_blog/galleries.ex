defmodule ExJagaimoBlog.Galleries do
  @moduledoc """
  The Galleries context: named collections of a blog's images. See
  `ExJagaimoBlog.Galleries.Gallery`.

  `favicon`, `hero`, and `author_bio` are "default" galleries -- every
  blog (or blog+author, for `author_bio`) gets exactly one, created
  lazily on first access by the `get_or_create_*` functions below rather
  than eagerly for every blog. Custom (user-created) galleries aren't
  built yet; `list_galleries_for_blog/1` exists ahead of that so callers
  have somewhere to list them once they do.
  """

  import Ecto.Query

  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.Galleries.Gallery

  def get_or_create_favicon_gallery(blog_id) do
    get_or_create_default(blog_id, nil, "favicon", "Favicon", "favicon", true)
  end

  def get_or_create_hero_gallery(blog_id) do
    get_or_create_default(blog_id, nil, "hero", "Hero Images", "hero", false)
  end

  def get_or_create_author_bio_gallery(blog_id, user_id) do
    get_or_create_default(
      blog_id,
      user_id,
      "author_bio",
      "Author bio",
      "author-bio-#{user_id}",
      false
    )
  end

  @doc "Lists every gallery belonging to a blog, oldest first."
  def list_galleries_for_blog(blog_id) do
    Gallery
    |> where([g], g.blog_id == ^blog_id)
    |> order_by([g], asc: g.inserted_at)
    |> Repo.all()
  end

  defp get_or_create_default(blog_id, user_id, kind, name, slug, single_active) do
    case fetch_default(blog_id, user_id, kind) do
      %Gallery{} = gallery -> {:ok, gallery}
      nil -> insert_default(blog_id, user_id, kind, name, slug, single_active)
    end
  end

  defp fetch_default(blog_id, user_id, kind) do
    Gallery
    |> where([g], g.blog_id == ^blog_id and g.kind == ^kind)
    |> where_user_id(user_id)
    |> Repo.one()
  end

  defp where_user_id(query, nil), do: where(query, [g], is_nil(g.user_id))
  defp where_user_id(query, user_id), do: where(query, [g], g.user_id == ^user_id)

  # Races against a concurrent get_or_create for the same default gallery
  # are resolved by the partial unique indexes (galleries_one_*_per_blog*):
  # the loser's insert fails the corresponding unique_constraint in
  # Gallery.changeset/2, and re-fetching then finds the winner's row.
  defp insert_default(blog_id, user_id, kind, name, slug, single_active) do
    attrs = %{
      blog_id: blog_id,
      user_id: user_id,
      kind: kind,
      name: name,
      slug: slug,
      single_active: single_active
    }

    case %Gallery{} |> Gallery.changeset(attrs) |> Repo.insert() do
      {:ok, gallery} ->
        {:ok, gallery}

      {:error, changeset} ->
        case fetch_default(blog_id, user_id, kind) do
          %Gallery{} = gallery -> {:ok, gallery}
          nil -> {:error, changeset}
        end
    end
  end
end
