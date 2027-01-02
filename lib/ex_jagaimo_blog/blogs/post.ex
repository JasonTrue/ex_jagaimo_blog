defmodule ExJagaimoBlog.Blogs.Post do
  @moduledoc """
    Represents a blog post.
  """
  use Ecto.Schema

  @timestamps_opts [type: :utc_datetime]

  import Ecto.Changeset
  import Ecto.Query, only: [from: 2]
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
    field :status, :string, default: "draft"

    # Manual overrides for the social card (OpenGraph/Twitter/Pinterest)
    # rendered for this post, both nullable. When blank,
    # `ExJagaimoBlogWeb.Helpers.SocialCardHelper` falls back to
    # `ExJagaimoBlog.SocialCards`' description/representative image instead.
    field :summary, :string
    field :social_image_url, :string

    # Written only by ExJagaimoBlog.Summaries, never cast from a request.
    field :generated_summary, :string
    field :generated_summary_digest, :string

    many_to_many :tags, ExJagaimoBlog.Tags.Tag,
      join_through: ExJagaimoBlog.Tags.PostTagging,
      on_replace: :delete

    timestamps()
  end

  # Shared, lenient base: only blog_id/user_id are ever truly required --
  # everything else can be blank while a post is still being drafted. Note
  # `:status` is deliberately never cast here (or anywhere): it only ever
  # moves via maybe_put_status/2 and unpublish_changeset/1 below, never from
  # caller-supplied attrs,
  # so a request can't unpublish a post (or skip validation by claiming
  # "published") by slipping a status param through autosave/publish.
  @doc false
  def changeset(post, attrs) do
    post
    |> cast(attrs, [
      :title,
      :story,
      :slug,
      :publish_at,
      :approved,
      :blog_id,
      :user_id,
      :summary,
      :social_image_url
    ])
    |> validate_required([:blog_id, :user_id])
    |> maybe_put_slug()
    |> unique_constraint(:slug, name: :posts_slug_blog_id_index)
  end

  @doc """
  For autosaving a draft: same lenient validation as `changeset/2`, title/
  story optional. Used both for a still-drafting post and for a
  background autosave of an already-published post's in-progress edits
  (status/search-indexing are untouched either way -- only
  `publish_changeset/2`'s explicit Save/Publish action changes those).
  """
  def draft_changeset(post, attrs), do: changeset(post, attrs)

  @doc """
  For the explicit Save/Publish action: requires title/story, stamps
  `publish_at` (once, like today), and promotes `status` from "draft" to
  "published" -- editing an already-published post leaves its status (and
  `publish_at`) alone, same "only set once" shape as `maybe_put_publish_at/1`.
  """
  def publish_changeset(post, attrs) do
    post
    |> changeset(attrs)
    |> validate_required([:title, :story])
    |> maybe_put_publish_at()
    |> maybe_put_status("published")
  end

  @doc """
  Returns a post to draft. Keeps `publish_at` and the slug, so publishing it
  again restores the same date and address.
  """
  def unpublish_changeset(post), do: change(post, status: "draft")

  defp maybe_put_slug(changeset) do
    case get_field(changeset, :slug) do
      slug when slug in [nil, ""] ->
        case get_field(changeset, :title) do
          nil ->
            changeset

          title ->
            changeset |> put_change(:slug, slugify(title)) |> prepare_changes(&number_slug/1)
        end

      _slug ->
        changeset
    end
  end

  # A title with no Latin letters or digits, such as an all-Japanese one,
  # leaves nothing to build a slug from.
  defp slugify(title) do
    title
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
    |> case do
      "" -> "post"
      slug -> slug
    end
  end

  defp number_slug(changeset) do
    slug = get_field(changeset, :slug)
    blog_id = get_field(changeset, :blog_id)

    taken =
      from(p in __MODULE__,
        where: p.blog_id == ^blog_id and (p.slug == ^slug or like(p.slug, ^"#{slug}-%")),
        select: p.slug
      )
      |> changeset.repo.all()
      |> MapSet.new()

    put_change(changeset, :slug, first_free(slug, taken))
  end

  defp first_free(slug, taken) do
    [slug]
    |> Stream.concat(Stream.map(Stream.iterate(2, &(&1 + 1)), &"#{slug}-#{&1}"))
    |> Enum.find(&(&1 not in taken))
  end

  defp maybe_put_publish_at(changeset) do
    case get_field(changeset, :publish_at) do
      nil -> put_change(changeset, :publish_at, DateTime.utc_now() |> DateTime.truncate(:second))
      _publish_at -> changeset
    end
  end

  defp maybe_put_status(changeset, status) do
    case get_field(changeset, :status) do
      "draft" -> put_change(changeset, :status, status)
      _already_set -> changeset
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
  def to_param(%Post{slug: nil, alternate_id: nil, id: id}), do: to_string(id)
  def to_param(%Post{slug: nil, alternate_id: id}), do: to_string(id)
  def to_param(%Post{slug: slug}), do: slug
end
