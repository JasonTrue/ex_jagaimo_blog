defmodule ExJagaimoBlogWeb.CommentController do
  @moduledoc """
  Lets a blog's authors choose which comments readers see.
  """
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Comments

  import ExJagaimoBlogWeb.CommonViewHelpers, only: [can_manage_posts?: 1, permalink_path: 2]
  import ExJagaimoBlogWeb.Helpers.BlogHelper
  import ExJagaimoBlogWeb.UserAuth, only: [require_authenticated_user: 2]

  plug :put_blog_assign
  plug :require_authenticated_user
  plug :require_blog_author
  plug :reject_when_readonly

  def approve(conn, %{"id" => id}), do: update(conn, id, &Comments.approve/1)
  def hide(conn, %{"id" => id}), do: update(conn, id, &Comments.hide/1)

  defp update(conn, id, change) do
    {:ok, comment} = conn.assigns.blog |> Comments.get_comment!(id) |> change.()
    post = Blogs.get_post!(comment.commentable_id)
    redirect(conn, to: "#{permalink_path(conn, post)}#comment-#{comment.id}")
  end

  defp put_blog_assign(conn, _opts), do: maybe_set_blog(conn)

  defp require_blog_author(conn, _opts) do
    if can_manage_posts?(conn) do
      conn
    else
      conn
      |> put_status(:forbidden)
      |> put_view(ExJagaimoBlogWeb.ErrorHTML)
      |> render("403.html")
      |> halt()
    end
  end

  defp reject_when_readonly(conn, _opts),
    do: ExJagaimoBlogWeb.Plugs.ReadonlyGuard.reject_if_enabled(conn, ~p"/")
end
