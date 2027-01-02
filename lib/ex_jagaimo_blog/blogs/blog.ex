defmodule ExJagaimoBlog.Blogs.Blog do
  @moduledoc """
    Supports management and configuration of blogs.
  """

  use Ecto.Schema

  @timestamps_opts [type: :utc_datetime]

  import Ecto.Changeset
  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.EncryptedBinary
  alias ExJagaimoBlog.TimeZones

  @s3_auth_modes ~w(instance_profile explicit_keys)
  @google_analytics_format ~r/^(G-[A-Z0-9]+|UA-\d+-\d+)$/
  @email_format ~r/^[^@,;\s]+@[^@,;\s]+$/

  schema "blogs" do
    field :name, :string
    field :subheading, :string
    field :host, :string
    field :image_cdn_url_pattern, :string
    field :google_analytics, :string
    field :supports_ssl, :boolean
    field :s3_bucket_name, :string
    field :s3_region, :string
    field :s3_auth_mode, :string, default: "instance_profile"
    field :s3_access_key_id, :string
    field :s3_secret_access_key, EncryptedBinary
    field :company_name, :string
    field :company_address, :string
    field :privacy_contact_email, :string
    field :jurisdiction, :string
    field :cookie_consent_enabled, :boolean, default: false
    field :time_zone, :string, default: "Etc/UTC"
    has_many :posts, Post
    timestamps()
  end

  def s3_auth_modes, do: @s3_auth_modes

  @doc """
  Whether this blog needs the cookie-consent banner/gate at all: either it
  has a non-essential cookie in play already (Google Analytics), or its
  owner has explicitly opted in (e.g. anticipating some other non-essential
  cookie/tracker added outside this app). A blog with neither has nothing
  to ask consent for.
  """
  def cookie_consent_required?(%__MODULE__{} = blog) do
    blog.google_analytics not in [nil, ""] or blog.cookie_consent_enabled
  end

  def changeset(blog, attrs) do
    blog
    |> cast(attrs, [
      :name,
      :subheading,
      :host,
      :image_cdn_url_pattern,
      :google_analytics,
      :supports_ssl,
      :s3_bucket_name,
      :s3_region,
      :s3_auth_mode,
      :s3_access_key_id,
      :s3_secret_access_key,
      :company_name,
      :company_address,
      :privacy_contact_email,
      :jurisdiction,
      :cookie_consent_enabled,
      :time_zone
    ])
    |> validate_required([:name, :time_zone])
    |> validate_change(:time_zone, fn :time_zone, zone ->
      if TimeZones.valid?(zone), do: [], else: [time_zone: "isn't a known time zone"]
    end)
    |> drop_blank_secret()
    |> validate_format(:google_analytics, @google_analytics_format,
      message:
        "must be a Google Analytics measurement id (e.g. G-XXXXXXXXXX) or a legacy Universal Analytics id (e.g. UA-XXXXXXXX-X)"
    )
    |> validate_format(:privacy_contact_email, @email_format,
      message: "must be a valid email address"
    )
    |> validate_inclusion(:s3_auth_mode, @s3_auth_modes)
    |> validate_explicit_keys_present()
    |> validate_consent_contact_fields_present()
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

  # Enabling the cookie consent banner independently of Google Analytics
  # (see cookie_consent_required?/1) only makes sense if the generated
  # Cookie/Privacy Policy pages can actually say who's asking and how to
  # reach them.
  defp validate_consent_contact_fields_present(changeset) do
    if get_field(changeset, :cookie_consent_enabled) do
      validate_required(changeset, [:company_address, :privacy_contact_email, :jurisdiction])
    else
      changeset
    end
  end
end
