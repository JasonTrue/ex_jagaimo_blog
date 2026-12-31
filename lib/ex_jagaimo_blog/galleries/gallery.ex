defmodule ExJagaimoBlog.Galleries.Gallery do
  @moduledoc """
    A named collection of a blog's images. `favicon`, `hero`, and
    `author_bio` are "default" kinds -- every blog (or blog+author, for
    `author_bio`) gets exactly one, created on demand by
    `ExJagaimoBlog.Galleries`. `custom` galleries (user-created, not built
    yet) are the general case this model exists to support.

    `single_active` controls whether `ExJagaimoBlog.Images.activate_image/1`
    treats this gallery's images as mutually exclusive (favicon: at most one
    active at a time) or independent (hero and, by default, custom: any
    number active at once).
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias ExJagaimoBlog.Accounts.User
  alias ExJagaimoBlog.Blogs.Blog

  @timestamps_opts [type: :utc_datetime]

  @kinds ~w(favicon hero author_bio custom)

  schema "galleries" do
    belongs_to :blog, Blog
    belongs_to :user, User
    field :kind, :string
    field :name, :string
    field :slug, :string
    field :single_active, :boolean, default: false

    timestamps()
  end

  def kinds, do: @kinds

  def changeset(gallery, attrs) do
    gallery
    |> cast(attrs, [:blog_id, :user_id, :kind, :name, :slug, :single_active])
    |> validate_required([:blog_id, :kind, :name, :slug])
    |> validate_inclusion(:kind, @kinds)
    |> validate_author_bio_user_id()
    |> foreign_key_constraint(:blog_id)
    |> foreign_key_constraint(:user_id)
    |> unique_constraint(:slug, name: :galleries_blog_id_slug_index)
    |> unique_constraint(:blog_id, name: :galleries_one_favicon_per_blog)
    |> unique_constraint(:blog_id, name: :galleries_one_hero_per_blog)
    |> unique_constraint([:blog_id, :user_id], name: :galleries_one_author_bio_per_blog_author)
  end

  defp validate_author_bio_user_id(changeset) do
    kind = get_field(changeset, :kind)
    user_id = get_field(changeset, :user_id)

    cond do
      kind == "author_bio" and is_nil(user_id) ->
        add_error(changeset, :user_id, "can't be blank")

      kind != "author_bio" and not is_nil(user_id) ->
        add_error(changeset, :user_id, "must be blank unless kind is author_bio")

      true ->
        changeset
    end
  end
end
