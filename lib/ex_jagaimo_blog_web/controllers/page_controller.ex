defmodule ExJagaimoBlogWeb.PageController do
  @moduledoc """
  A blog's standalone pages. Anyone can read a published page; the blog's
  authors and site admins manage them.
  """
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Pages
  alias ExJagaimoBlog.Pages.Page
  alias ExJagaimoBlogWeb.Helpers.SocialCardHelper

  import ExJagaimoBlogWeb.Helpers.BlogHelper
  import ExJagaimoBlogWeb.UserAuth, only: [require_authenticated_user: 2]

  plug :put_blog_assign
  plug :require_blog
  plug :require_authenticated_user when action != :show
  plug :require_blog_manager when action != :show
  plug :reject_when_readonly when action in [:create, :update, :delete]

  def index(conn, _params) do
    pages = Pages.list_pages(conn.assigns.blog)
    render(conn, "index.html", pages: pages, title: gettext("Pages"))
  end

  def show(conn, %{"slug" => slug}) do
    page =
      if can_manage_blog?(conn),
        do: Pages.get_page!(conn.assigns.blog, slug),
        else: Pages.get_published_page!(conn.assigns.blog, slug)

    conn
    |> assign(:social_card, SocialCardHelper.for_page(conn, page))
    |> render("show.html", page: page, title: page.title)
  end

  def new(conn, _params), do: render_new(conn, Pages.change_page(%Page{}))

  def create(conn, %{"page" => params}) do
    case Pages.create_page(conn.assigns.blog, params) do
      {:ok, page} -> saved(conn, page)
      {:error, changeset} -> render_new(conn, changeset)
    end
  end

  def edit(conn, %{"slug" => slug}) do
    page = Pages.get_page!(conn.assigns.blog, slug)
    render_edit(conn, page, Pages.change_page(page))
  end

  def update(conn, %{"slug" => slug, "page" => params}) do
    page = Pages.get_page!(conn.assigns.blog, slug)

    case Pages.update_page(page, params) do
      {:ok, page} -> saved(conn, page)
      {:error, changeset} -> render_edit(conn, page, changeset)
    end
  end

  def delete(conn, %{"slug" => slug}) do
    {:ok, _page} = conn.assigns.blog |> Pages.get_page!(slug) |> Pages.delete_page()

    conn
    |> put_flash(:info, gettext("Page deleted."))
    |> redirect(to: ~p"/pages")
  end

  # The changeset for an untouched new page has errors, but no action yet, so
  # the form doesn't show them.
  defp render_new(conn, changeset) do
    render(conn, "new.html",
      changeset: changeset,
      action: ~p"/pages",
      title: gettext("New page")
    )
  end

  defp render_edit(conn, page, changeset) do
    render(conn, "edit.html",
      page: page,
      changeset: changeset,
      action: ~p"/pages/#{page}",
      title: gettext("Edit page: %{title}", title: page.title)
    )
  end

  defp saved(conn, page) do
    conn
    |> put_flash(:info, gettext("Page saved."))
    |> redirect(to: ~p"/pages/#{page}")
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

  defp require_blog_manager(conn, _opts) do
    if can_manage_blog?(conn) do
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
    do: ExJagaimoBlogWeb.Plugs.ReadonlyGuard.reject_if_enabled(conn, ~p"/pages")

  defdelegate can_manage_blog?(conn), to: ExJagaimoBlogWeb.CommonViewHelpers
end
