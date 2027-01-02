defmodule ExJagaimoBlog.Comments.Comment do
  @moduledoc """
  A reader's comment on a post. Only approved ones are shown.

  An entry with a `trackback_name` is an automatic notice that another page
  linked to the post, not something a reader wrote.
  """
  use Ecto.Schema

  schema "comments" do
    belongs_to :user, ExJagaimoBlog.Accounts.User
    field :commentable_type, :string
    field :commentable_id, :integer
    field :title, :string
    field :comment, :string
    field :visitor_name, :string
    field :title_url, :string
    field :trackback_name, :string
    field :status, :string, default: "pending"

    timestamps()
  end

  @doc """
  Who wrote the comment, or `nil`. The name they gave comes first, because the
  old blog also put its owner's account on comments from visitors.
  """
  def author_name(%__MODULE__{visitor_name: name, user: user}),
    do: presence(name) || (user && presence(user.name))

  defp presence(name), do: if(String.trim(name || "") != "", do: String.trim(name))
end
