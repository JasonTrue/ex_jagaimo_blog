defmodule ExJagaimoBlogWeb.SharedDraftController do
  @moduledoc """
  Shows a draft to anyone who has the private link its author made for it.
  """
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlogWeb.CommonViewHelpers
  import ExJagaimoBlogWeb.Helpers.BlogHelper

  def show(conn, %{"token" => token}) do
    conn = maybe_set_blog(conn)
    post = Blogs.get_shared_post!(conn.assigns[:blog], token)

    conn =
      conn
      |> put_resp_header("x-robots-tag", "noindex, nofollow")
      |> put_resp_header("referrer-policy", "no-referrer")

    if post.status == "draft" do
      conn
      # Google Analytics would record the private address.
      |> assign(:blog, %{conn.assigns.blog | google_analytics: nil})
      |> put_view(ExJagaimoBlogWeb.PostHTML)
      |> render("shared_draft.html", post: post, title: post.title || gettext("Draft"))
    else
      redirect(conn, to: CommonViewHelpers.permalink_path(conn, post))
    end
  end
end
