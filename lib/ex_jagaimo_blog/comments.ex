defmodule ExJagaimoBlog.Comments do
  @moduledoc """
  Readers' comments on posts. See `ExJagaimoBlog.Comments.Comment`.
  """
  import Ecto.Query

  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.Comments.Comment
  alias ExJagaimoBlog.Repo

  @doc "The comments on `post` that readers can see, oldest first."
  def list_approved(%Post{} = post), do: post |> on_post() |> approved() |> Repo.all()

  @doc "Every comment on `post`, including hidden ones, oldest first."
  def list_all(%Post{} = post), do: post |> on_post() |> Repo.all()

  @doc "Whether readers can see a comment anywhere on the blog."
  def any_approved?(%Blog{} = blog) do
    blog |> on_blog() |> approved() |> where([post: p], p.status == "published") |> Repo.exists?()
  end

  def get_comment!(%Blog{} = blog, id), do: blog |> on_blog() |> Repo.get!(id)

  def approve(%Comment{} = comment), do: set_status(comment, "approved")
  def hide(%Comment{} = comment), do: set_status(comment, "hidden")

  defp set_status(comment, status),
    do: comment |> Ecto.Changeset.change(status: status) |> Repo.update()

  defp on_post(%Post{id: id}) do
    from c in written(),
      where: c.commentable_id == ^id,
      order_by: [c.inserted_at, c.id],
      preload: :user
  end

  defp on_blog(%Blog{id: id}) do
    from c in written(),
      join: p in Post,
      as: :post,
      on: p.id == c.commentable_id,
      where: p.blog_id == ^id
  end

  defp written do
    from c in Comment,
      where: c.commentable_type == "Post" and (is_nil(c.trackback_name) or c.trackback_name == "")
  end

  defp approved(query), do: where(query, [c], c.status == "approved")
end
