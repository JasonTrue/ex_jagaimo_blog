defmodule ExJagaimoBlog.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  alias ExJagaimoBlog.YoutubeVideos

  @timestamps_opts [type: :utc_datetime]

  schema "users" do
    field :name, :string
    field :email, :string
    field :password, :string, virtual: true, redact: true
    field :hashed_password, :string, redact: true
    field :confirmed_at, :naive_datetime
    field :authenticated_at, :naive_datetime, virtual: true
    field :is_admin, :boolean, default: false
    field :bio, :string
    field :has_youtube_video, :boolean, default: false
    embeds_many :links, ExJagaimoBlog.Accounts.Link, on_replace: :delete

    timestamps()
  end

  @doc """
  A user changeset for registering or changing the email.

  It requires the email to change otherwise an error is added.

  ## Options

    * `:validate_unique` - Set to false if you don't want to validate the
      uniqueness of the email, useful when displaying live validations.
      Defaults to `true`.
  """
  def email_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:name, :email])
    |> validate_required([:name])
    |> validate_email(opts)
  end

  defp validate_email(changeset, opts) do
    changeset =
      changeset
      |> validate_required([:email])
      |> validate_format(:email, ~r/^[^@,;\s]+@[^@,;\s]+$/,
        message: "must have the @ sign and no spaces"
      )
      |> validate_length(:email, max: 160)

    if Keyword.get(opts, :validate_unique, true) do
      changeset
      |> unsafe_validate_unique(:email, ExJagaimoBlog.Repo)
      |> unique_constraint(:email)
      |> validate_email_changed()
    else
      changeset
    end
  end

  defp validate_email_changed(changeset) do
    if get_field(changeset, :email) && get_change(changeset, :email) == nil do
      add_error(changeset, :email, "did not change")
    else
      changeset
    end
  end

  @doc """
  A user changeset for changing the password.

  It is important to validate the length of the password, as long passwords may
  be very expensive to hash for certain algorithms.

  ## Options

    * `:hash_password` - Hashes the password so it can be stored securely
      in the database and ensures the password field is cleared to prevent
      leaks in the logs. If password hashing is not needed and clearing the
      password field is not desired (like when using this changeset for
      validations on a LiveView form), this option can be set to `false`.
      Defaults to `true`.
  """
  def password_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:password])
    |> validate_confirmation(:password, message: "does not match password")
    |> validate_password(opts)
  end

  defp validate_password(changeset, opts) do
    changeset
    |> validate_required([:password])
    |> validate_length(:password, min: 12, max: 72)
    |> maybe_hash_password(opts)
  end

  defp maybe_hash_password(changeset, opts) do
    hash_password? = Keyword.get(opts, :hash_password, true)
    password = get_change(changeset, :password)

    if hash_password? && password && changeset.valid? do
      changeset
      |> put_change(:hashed_password, Argon2.hash_pwd_salt(password))
      |> delete_change(:password)
    else
      changeset
    end
  end

  @doc """
  A user changeset for editing the author biography shown on their
  public author page.
  """
  def bio_changeset(user, attrs) do
    user |> cast(attrs, [:bio]) |> YoutubeVideos.put_has_youtube_video(:bio)
  end

  @doc "A user changeset for replacing the links shown on their author page and posts."
  def links_changeset(user, attrs) do
    user
    |> cast(attrs, [])
    |> cast_embed(:links)
    |> validate_length(:links, max: 20)
  end

  @doc """
  Confirms the account by setting `confirmed_at`.
  """
  def confirm_changeset(user) do
    now = NaiveDateTime.utc_now(:second)
    change(user, confirmed_at: now)
  end

  # The legacy Devise app only ever produced bcrypt hashes ($2a$/$2b$/$2y$);
  # every hash this app creates on its own is argon2 ($argon2id$...).
  @legacy_bcrypt_hash ~r/^\$2[aby]\$/

  @doc """
  Verifies the password.

  New passwords are hashed with argon2, but users migrated from the legacy
  app still have a bcrypt hash until they log in successfully (see
  `Accounts.get_user_by_email_and_password/2`) or change their password, so
  both formats are checked here.

  If there is no user or the user doesn't have a password, we call
  `Argon2.no_user_verify/0` to avoid timing attacks.
  """
  def valid_password?(%ExJagaimoBlog.Accounts.User{hashed_password: hashed_password}, password)
      when is_binary(hashed_password) and byte_size(password) > 0 do
    if legacy_password_hash?(hashed_password) do
      Bcrypt.verify_pass(password, hashed_password)
    else
      Argon2.verify_pass(password, hashed_password)
    end
  end

  def valid_password?(_, _) do
    Argon2.no_user_verify()
    false
  end

  @doc """
  Whether `user`'s stored hash is still in the legacy bcrypt format, rather
  than argon2.
  """
  def legacy_password_hash?(%ExJagaimoBlog.Accounts.User{hashed_password: hashed_password}) do
    legacy_password_hash?(hashed_password)
  end

  def legacy_password_hash?(hashed_password) when is_binary(hashed_password) do
    String.match?(hashed_password, @legacy_bcrypt_hash)
  end

  def legacy_password_hash?(_), do: false
end
