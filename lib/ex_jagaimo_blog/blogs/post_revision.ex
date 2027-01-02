defmodule ExJagaimoBlog.Blogs.PostRevision do
  @moduledoc """
  What a post said at one point. `saved` is false for an autosave. `user` is
  whoever made the change, when that's known.

  Most versions are stored as `story_delta`, the difference from the next newer
  one. `ExJagaimoBlog.Blogs.PostHistory` fills in `story` when reading them.
  """
  use Ecto.Schema

  schema "post_revisions" do
    belongs_to :post, ExJagaimoBlog.Blogs.Post
    belongs_to :user, ExJagaimoBlog.Accounts.User
    field :title, :string
    field :story, :string
    field :story_delta, :map
    field :summary, :string
    field :saved, :boolean, default: false

    timestamps(type: :utc_datetime)
  end
end
