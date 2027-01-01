defmodule ExJagaimoBlogWeb.AuthorController do
  @moduledoc """
  Shows an author's name and the posts they've written on the blog
  resolved from the current request's host -- an author who writes for
  more than one blog gets a separate page (and post list) per blog.

  Only users with an authorship for that blog have a page here; anyone
  else's id 404s, same as a post that doesn't exist.
  """
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlogWeb.Helpers.SocialCardHelper

  import ExJagaimoBlogWeb.Helpers.BlogHelper

  plug :put_blog_assign
  plug :require_blog

  def show(conn, %{"id" => id}) do
    user = Blogs.get_author!(id, conn.assigns.blog)

    posts =
      Blogs.query_posts()
      |> Blogs.only_published()
      |> Blogs.preload_post_associations()
      |> Blogs.reverse_chronological()
      |> Blogs.filter_posts_by_blog(conn.assigns.blog)
      |> Blogs.filter_posts_by_user(user)
      |> Blogs.take_posts()

    conn
    |> assign(:social_card, SocialCardHelper.for_author(conn, user))
    |> render("show.html", user: user, posts: posts, title: user.name)
  end

  defp put_blog_assign(conn, _opts), do: maybe_set_blog(conn)

  defp require_blog(conn, _opts) do
    if conn.assigns[:blog] do
      conn
    else
      conn
      |> put_flash(:error, gettext("This domain is not yet configured."))
      |> redirect(to: ~p"/blogs")
      |> halt()
    end
  end
end
