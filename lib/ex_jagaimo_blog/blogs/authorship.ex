defmodule ExJagaimoBlog.Blogs.Authorship do
  @moduledoc """
    Links a user to a blog they are allowed to write posts for.
  """

  use Ecto.Schema

  @timestamps_opts [type: :utc_datetime]

  import Ecto.Changeset
  alias ExJagaimoBlog.Accounts.User
  alias ExJagaimoBlog.Blogs.Blog

  schema "authorships" do
    belongs_to :user, User
    belongs_to :blog, Blog
    field :admin, :boolean
    timestamps()
  end

  def changeset(authorship, attrs) do
    authorship
    |> cast(attrs, [:user_id, :blog_id, :admin])
    |> validate_required([:user_id, :blog_id])
  end
end
