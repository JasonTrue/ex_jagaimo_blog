defmodule ExJagaimoBlog.Pages.Page do
  @moduledoc """
  A standalone page on a blog, such as "About". Unlike a post it has no date,
  tags or author, and isn't in the archive or feeds.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias ExJagaimoBlog.YoutubeVideos

  alias ExJagaimoBlog.Blogs.Blog

  @timestamps_opts [type: :utc_datetime]
  @derive {Phoenix.Param, key: :slug}

  schema "pages" do
    field :title, :string
    field :slug, :string
    field :body, :string
    field :published, :boolean, default: false
    field :has_youtube_video, :boolean, default: false
    belongs_to :blog, Blog

    timestamps()
  end

  def changeset(page, attrs) do
    page
    |> cast(attrs, [:title, :slug, :body, :published])
    |> YoutubeVideos.put_has_youtube_video(:body)
    |> update_change(:slug, &normalize_slug/1)
    |> validate_required([:title])
    |> validate_length(:title, max: 200)
    |> put_slug_from_title()
    |> validate_slug()
  end

  defp normalize_slug(nil), do: nil
  defp normalize_slug(slug), do: slug |> String.trim() |> String.downcase()

  defp put_slug_from_title(changeset) do
    with nil <- get_field(changeset, :slug),
         title when is_binary(title) <- get_field(changeset, :title),
         slug when slug != "" <- slugify(title) do
      put_change(changeset, :slug, slug)
    else
      _ -> changeset
    end
  end

  defp slugify(title) do
    title
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end

  defp validate_slug(%{valid?: false} = changeset), do: changeset

  defp validate_slug(changeset) do
    changeset
    |> validate_required([:slug],
      message: "can't be made from this title; please enter an address"
    )
    |> validate_length(:slug, max: 100)
    |> validate_format(:slug, ~r/\A[a-z0-9]+(-[a-z0-9]+)*\z/,
      message: "can only have letters a to z, numbers, and single hyphens between them"
    )
    # /pages/new is the form for a new page.
    |> validate_exclusion(:slug, ["new"])
    |> unique_constraint(:slug,
      name: :pages_blog_id_slug_index,
      message: "is already used by another page"
    )
  end
end
