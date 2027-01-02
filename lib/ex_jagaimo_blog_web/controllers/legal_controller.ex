defmodule ExJagaimoBlogWeb.LegalController do
  @moduledoc """
  Renders an auto-generated Privacy Policy and Cookie Policy for the blog
  resolved from the current request's host -- see `LegalHTML` for how the
  text itself is built from that blog's fields.
  """
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.Comments
  import ExJagaimoBlogWeb.Helpers.BlogHelper

  plug :put_blog_assign
  plug :require_blog

  def privacy(%Plug.Conn{assigns: %{blog: %Blog{} = blog}} = conn, _params) do
    render(conn, "privacy.html",
      blog: blog,
      has_comments: Comments.any_approved?(blog),
      has_youtube_videos: Blogs.has_youtube_videos?(blog),
      title: gettext("Privacy Policy")
    )
  end

  def cookies(%Plug.Conn{assigns: %{blog: %Blog{} = blog}} = conn, _params) do
    render(conn, "cookies.html",
      blog: blog,
      has_youtube_videos: Blogs.has_youtube_videos?(blog),
      title: gettext("Cookie Policy")
    )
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
