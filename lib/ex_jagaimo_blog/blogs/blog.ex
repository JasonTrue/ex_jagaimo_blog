defmodule ExJagaimoBlog.Blogs.Blog do
  @moduledoc """
    Supports management and configuration of blogs.
  """

  use Ecto.Schema

  @timestamps_opts [type: :utc_datetime]

  import Ecto.Changeset
  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.EncryptedBinary

  @s3_auth_modes ~w(instance_profile explicit_keys)
  @google_analytics_format ~r/^(G-[A-Z0-9]+|UA-\d+-\d+)$/

  schema "blogs" do
    field :name, :string
    field :subheading, :string
    field :description, :string
    field :host, :string
    field :image_cdn_url_pattern, :string
    field :google_analytics, :string
    field :supports_ssl, :boolean
    field :s3_bucket_name, :string
    field :s3_region, :string
    field :s3_auth_mode, :string, default: "instance_profile"
    field :s3_access_key_id, :string
    field :s3_secret_access_key, EncryptedBinary
    has_many :posts, Post
    timestamps()
  end

  def s3_auth_modes, do: @s3_auth_modes

  def changeset(blog, attrs) do
    blog
    |> cast(attrs, [
      :name,
      :subheading,
      :description,
      :host,
      :image_cdn_url_pattern,
      :google_analytics,
      :supports_ssl,
      :s3_bucket_name,
      :s3_region,
      :s3_auth_mode,
      :s3_access_key_id,
      :s3_secret_access_key
    ])
    |> validate_required([:name])
    |> drop_blank_secret()
    |> validate_format(:google_analytics, @google_analytics_format,
      message:
        "must be a Google Analytics measurement id (e.g. G-XXXXXXXXXX) or a legacy Universal Analytics id (e.g. UA-XXXXXXXX-X)"
    )
    |> validate_inclusion(:s3_auth_mode, @s3_auth_modes)
    |> validate_explicit_keys_present()
  end

  # A blank submitted secret means "leave it unchanged" (e.g. the field was
  # left empty on an edit form rather than retyped) -- not "clear it out".
  # cast/3 already normalizes an empty-string param to a `nil` change (its
  # own empty_values handling, ahead of the type's own cast/1), so dropping
  # that change here falls back to the existing persisted value for an
  # update, while still leaving the field correctly unset -- which
  # validate_explicit_keys_present/1 still requires when needed -- for a
  # brand new blog.
  defp drop_blank_secret(changeset) do
    case get_change(changeset, :s3_secret_access_key) do
      nil -> delete_change(changeset, :s3_secret_access_key)
      _ -> changeset
    end
  end

  defp validate_explicit_keys_present(changeset) do
    if get_field(changeset, :s3_auth_mode) == "explicit_keys" do
      validate_required(changeset, [:s3_access_key_id, :s3_secret_access_key])
    else
      changeset
    end
  end
end
