defmodule ExJagaimoBlogWeb.BlogController do
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.Blog
  alias Plug.Conn
  import ExJagaimoBlogWeb.UserAuth, only: [require_authenticated_user: 2, require_admin_user: 2]

  plug :require_authenticated_user
  plug :require_admin_user when action in [:new, :create, :delete]
  plug :require_blog_manager when action in [:show, :edit, :update]
  plug :reject_when_readonly when action in [:create, :update, :delete]

  def action(conn, _params) do
    conn =
      conn
      |> assign(:host_suffix, host_suffix())

    args = [conn, conn.params]
    apply(__MODULE__, action_name(conn), args)
  end

  @spec index(%Conn{}, map()) :: no_return()
  def index(conn, _params) do
    blogs = Blogs.list_manageable_blogs(conn.assigns.current_scope.user)
    render(conn, "index.html", blogs: blogs, title: gettext("Blogs"))
  end

  @spec new(%Conn{}, map()) :: no_return()
  def new(conn, _params) do
    changeset = Blogs.change_blog(%Blog{})
    render(conn, "new.html", changeset: changeset, title: gettext("New blog"))
  end

  @spec create(%Conn{}, map()) :: no_return()
  def create(conn, %{"blog" => blog_params}) do
    case Blogs.create_blog(blog_params) do
      {:ok, blog} ->
        conn
        |> put_flash(:info, "Blog created successfully.")
        |> redirect(to: ~p"/blogs/#{blog}")

      {:error, %Ecto.Changeset{} = changeset} ->
        render(conn, "new.html", changeset: changeset, title: gettext("New blog"))
    end
  end

  @spec show(%Conn{}, map()) :: no_return()
  def show(%{assigns: %{managed_blog: blog}} = conn, _params) do
    render(conn, "show.html",
      blog: blog,
      title: gettext("Show blog configuration: %{blog_name}", blog_name: blog.name)
    )
  end

  @spec edit(%Conn{}, map()) :: no_return()
  def edit(%{assigns: %{managed_blog: blog}} = conn, _params) do
    changeset = Blogs.change_blog(blog)
    render(conn, "edit.html", blog: blog, changeset: changeset, title: edit_blog_title(blog))
  end

  @spec update(%Conn{}, map()) :: no_return()
  def update(%{assigns: %{managed_blog: blog}} = conn, %{"blog" => blog_params}) do
    case Blogs.update_blog(blog, blog_params) do
      {:ok, blog} ->
        conn
        |> put_flash(:info, "Blog updated successfully.")
        |> redirect(to: ~p"/blogs/#{blog}/edit")

      {:error, %Ecto.Changeset{} = changeset} ->
        render(conn, "edit.html", blog: blog, changeset: changeset, title: edit_blog_title(blog))
    end
  end

  @spec delete(%Conn{}, map()) :: no_return()
  def delete(conn, %{"id" => id}) do
    blog = Blogs.get_blog!(id)
    {:ok, _blog} = Blogs.delete_blog(blog)

    conn
    |> put_flash(:info, "Blog deleted successfully.")
    |> redirect(to: ~p"/blogs")
  end

  # Not assigned as :blog, which is the blog this request's host belongs to.
  defp require_blog_manager(conn, _opts) do
    blog = Blogs.get_blog!(conn.params["id"])

    if Blogs.can_manage?(conn.assigns.current_scope.user, blog) do
      assign(conn, :managed_blog, blog)
    else
      conn
      |> put_status(:forbidden)
      |> put_view(ExJagaimoBlogWeb.ErrorHTML)
      |> render("403.html")
      |> halt()
    end
  end

  defp reject_when_readonly(conn, _opts),
    do: ExJagaimoBlogWeb.Plugs.ReadonlyGuard.reject_if_enabled(conn, ~p"/blogs")

  defp edit_blog_title(blog), do: gettext("Edit blog: %{blog_name}", blog_name: blog.name)

  def host_suffix do
    opts =
      ExJagaimoBlogWeb.Endpoint.config(:domain_opts, [])
      |> Enum.into(%{})

    opts |> Map.get(:host_suffix, "")
  end
end
