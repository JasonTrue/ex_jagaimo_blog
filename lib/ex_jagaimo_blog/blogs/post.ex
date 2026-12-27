defmodule ExJagaimoBlog.Blogs.Post do
  @moduledoc """
    Represents a blog post.
  """
  use Ecto.Schema

  @timestamps_opts [type: :utc_datetime]

  import Ecto.Changeset
  alias ExJagaimoBlog.Accounts.User
  alias ExJagaimoBlog.Blogs.Blog

  schema "posts" do
    belongs_to :user, User
    belongs_to :blog, Blog
    field :title, :string
    field :story, :string
    field :publish_at, :utc_datetime
    field :approved, :boolean
    field :slug, :string
    field :alternate_id, :integer

    many_to_many :tags, ExJagaimoBlog.Tags.Tag,
      join_through: ExJagaimoBlog.Tags.PostTagging,
      on_replace: :delete

    timestamps()
  end

  @doc false
  def changeset(post, attrs) do
    post
    |> cast(attrs, [:title, :story, :slug, :publish_at, :approved, :blog_id, :user_id])
    |> validate_required([:title, :story, :blog_id, :user_id])
    |> maybe_put_slug()
    |> maybe_put_publish_at()
    |> unique_constraint(:slug, name: :posts_slug_blog_id_index)
  end

  defp maybe_put_slug(changeset) do
    case get_field(changeset, :slug) do
      slug when slug in [nil, ""] ->
        case get_field(changeset, :title) do
          nil -> changeset
          title -> put_change(changeset, :slug, slugify(title))
        end

      _slug ->
        changeset
    end
  end

  defp slugify(title) do
    title
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end

  defp maybe_put_publish_at(changeset) do
    case get_field(changeset, :publish_at) do
      nil -> put_change(changeset, :publish_at, DateTime.utc_now() |> DateTime.truncate(:second))
      _publish_at -> changeset
    end
  end

  @doc """
      Converts a %Post{} to a search index document. May raise
      Floki.ParseError if the `post.story` html is broken.

      Expects tags, blog and user attributes to be preloaded.
  """
  def to_search_doc!(%__MODULE__{} = post) do
    case to_search_doc(post) do
      {:ok, search_doc} -> search_doc
      {:error, context} -> raise ExJagaimoBlog.PostError, message: context
    end
  end

  @doc """
      Converts a %Post{} to a search index document.

      `publish_at` is stored as a unix timestamp since Meilisearch needs a
      number, not a date, to support range filters.

      Expects tags, blog and user attributes to be preloaded.
  """
  def to_search_doc(%__MODULE__{} = post) do
    case Floki.parse_fragment(post.story || "") do
      {:ok, story_parsed} ->
        {:ok,
         %{
           id: post.id,
           title: post.title,
           slug: post.slug,
           blog: %{
             id: post.blog.id,
             name: post.blog.name
           },
           author: post.user.name,
           publish_at: post.publish_at && DateTime.to_unix(post.publish_at),
           story_text: Floki.text(story_parsed),
           tags: post.tags |> Enum.map(& &1.name)
         }}

      error ->
        error
    end
  end
end

defimpl Phoenix.Param, for: ExJagaimoBlog.Blogs.Post do
  alias ExJagaimoBlog.Blogs.Post
  def to_param(%Post{slug: nil, alternate_id: nil, id: id}), do: id
  def to_param(%Post{slug: nil, alternate_id: id}), do: id
  def to_param(%Post{slug: slug}), do: slug
end
