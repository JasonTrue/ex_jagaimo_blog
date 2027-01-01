defmodule ExJagaimoBlog.Images.Image do
  @moduledoc """
    An uploaded image: a blog favicon/hero asset, a gallery item, a
    post-embedded image, or an author bio image. One schema covers every
    case. `favicon`/`hero`/`author_bio` images belong to a
    `ExJagaimoBlog.Galleries.Gallery` (see `gallery_id`, auto-resolved by
    `ExJagaimoBlog.Images.create_image/1`); `post_embed` images are
    identified by `post_id` instead and have no gallery. A `post_embed`
    image always has a `post_id` from the moment of upload --
    `ExJagaimoBlogWeb.PostController.new/2` creates a real draft post
    before `ExJagaimoBlogWeb.ImageUploadLive` is ever mounted.

    `theme` (blog-wide theming assets) is deliberately not a supported type
    yet -- it's likely to need the same multi-image handling as `gallery`
    rather than the single-image flow the other types use, so it's deferred
    until that's designed instead of being wired up as single-image now.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias ExJagaimoBlog.Accounts.User
  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.Galleries.Gallery
  alias ExJagaimoBlog.Images

  @timestamps_opts [type: :utc_datetime]

  @types ~w(favicon hero gallery post_embed author_bio)

  schema "images" do
    belongs_to :user, User
    belongs_to :blog, Blog
    belongs_to :post, Post
    belongs_to :gallery, Gallery
    field :type, :string
    field :uuid, :string
    field :s3_key, :string
    field :alt_text, :string
    field :content_type, :string
    field :byte_size, :integer
    field :active, :boolean, default: false

    # Resized favicon variants -- %{"32" => s3_key, "180" => s3_key, ...},
    # keyed by edge length in pixels. Populated asynchronously by
    # ExJagaimoBlog.Images.FaviconVariantsWorker after upload; empty for
    # every non-favicon type and briefly empty for a just-uploaded
    # favicon too.
    field :variants, :map, default: %{}

    # Not a column -- the owning Post/Gallery's own slug, used only to
    # compute s3_key at creation time. See ExJagaimoBlog.Images.path_for/4.
    field :slug, :string, virtual: true

    timestamps()
  end

  def types, do: @types

  def changeset(image, attrs) do
    image
    |> cast(attrs, [
      :user_id,
      :blog_id,
      :post_id,
      :gallery_id,
      :type,
      :uuid,
      :s3_key,
      :alt_text,
      :content_type,
      :byte_size,
      :active,
      :variants,
      :slug
    ])
    |> validate_required([:user_id, :blog_id, :type])
    |> validate_inclusion(:type, @types)
    |> put_uuid()
    |> put_s3_key()
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:blog_id)
    |> foreign_key_constraint(:post_id)
    |> foreign_key_constraint(:gallery_id)
    |> unique_constraint(:uuid)
  end

  defp put_uuid(changeset) do
    case get_field(changeset, :uuid) do
      nil -> put_change(changeset, :uuid, Ecto.UUID.generate())
      _uuid -> changeset
    end
  end

  defp put_s3_key(changeset) do
    if get_field(changeset, :s3_key) do
      changeset
    else
      user_id = get_field(changeset, :user_id)
      blog_id = get_field(changeset, :blog_id)
      type = get_field(changeset, :type)

      if user_id && blog_id && type do
        slug_or_uuid = get_field(changeset, :slug) || get_field(changeset, :uuid)
        put_change(changeset, :s3_key, Images.path_for(user_id, blog_id, type, slug_or_uuid))
      else
        changeset
      end
    end
  end
end
