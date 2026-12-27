defmodule ExJagaimoBlogWeb.PostController do
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.Post
  import ExJagaimoBlogWeb.Helpers.BlogHelper
  import ExJagaimoBlogWeb.UserAuth, only: [require_authenticated_user: 2]

  plug :put_blog_assign
  plug :require_blog when action in [:new, :create, :edit, :update, :delete]
  plug :require_authenticated_user when action in [:new, :create, :edit, :update, :delete]
  plug :require_blog_author when action in [:new, :create, :edit, :update, :delete]

  def index(conn, params) do
    ymd = params |> convert_date_params_to_fields()
    selected_tags = params["tags"] || []

    conn =
      conn
      |> assign(:title, posts_list_title(conn.assigns[:blog], date: ymd, tags: params["tags"]))

    filtered_posts =
      Blogs.query_posts()
      |> Blogs.preload_post_associations()
      |> Blogs.reverse_chronological()
      |> Blogs.maybe_filter_post_by_blog(conn.assigns[:blog])
      |> Blogs.maybe_filter_post_by_year_month_day(ymd)
      |> Blogs.maybe_filter_posts_by_tag_names(params["tags"])

    case get_format(conn) do
      "atom" ->
        render(conn, "archive_feed.atom",
          posts: Blogs.take_posts(filtered_posts),
          blog: conn.assigns[:blog]
        )

      _ ->
        paginated_posts =
          Blogs.paginate(filtered_posts, page: parse_page_number(params["page"]), page_size: 10)

        assigns =
          Map.merge(paginated_posts, %{
            ymd: ymd,
            selected_tags: selected_tags,
            years: Blogs.list_post_years_for_blog(conn.assigns[:blog]),
            tag_cloud: tag_cloud_for_blog(conn.assigns[:blog])
          })

        render(conn, "index.html", assigns)
    end
  end

  def show(conn, %{"id" => id} = params) do
    ymd = params |> convert_date_params_to_fields()

    post =
      Blogs.query_posts()
      |> Blogs.preload_post_associations()
      |> Blogs.maybe_filter_posts_by_blog(conn.assigns[:blog])
      |> Blogs.maybe_filter_post_by_year_month_day(ymd)
      |> Blogs.select_post!(id)

    render(conn, "show.html", post: post, title: post.title)
  end

  def feed(conn, _params) do
    posts = Blogs.feed_posts_for_blog(conn.assigns[:blog])

    render(conn, "feed.atom", posts: posts, blog: conn.assigns[:blog])
  end

  def new(conn, _params) do
    changeset = Blogs.change_post(%Post{})

    render(conn, "new.html", changeset: changeset, title: gettext("New post"))
  end

  def create(conn, %{"post" => post_params}) do
    post_params =
      post_params
      |> Map.put("blog_id", conn.assigns.blog.id)
      |> Map.put("user_id", conn.assigns.current_scope.user.id)

    case Blogs.create_post(post_params) do
      {:ok, post} ->
        conn
        |> put_flash(:info, "Post created successfully.")
        |> redirect(to: ~p"/posts/#{post}")

      {:error, %Ecto.Changeset{} = changeset} ->
        render(conn, "new.html",
          changeset: changeset,
          tags_input: Map.get(post_params, "tags", ""),
          title: gettext("New post")
        )
    end
  end

  def edit(conn, %{"id" => id}) do
    post =
      Blogs.query_posts()
      |> Blogs.preload_post_associations()
      |> Blogs.maybe_filter_posts_by_blog(conn.assigns[:blog])
      |> Blogs.select_post!(id)

    changeset = Blogs.change_post(post)

    render(conn, "edit.html",
      post: post,
      changeset: changeset,
      tags_input: Enum.map_join(post.tags, ", ", & &1.name)
    )
  end

  def update(conn, %{"id" => id, "post" => post_params}) do
    post =
      Blogs.query_posts()
      |> Blogs.maybe_filter_posts_by_blog(conn.assigns[:blog])
      |> Blogs.select_post!(id)

    # The author of an existing post is never reassigned by an edit; only
    # blog_id is server-derived here, matching the post's current blog.
    post_params =
      post_params
      |> Map.put("blog_id", conn.assigns.blog.id)
      |> Map.delete("user_id")

    case Blogs.update_post(post, post_params) do
      {:ok, post} ->
        conn
        |> put_flash(:info, "Post updated successfully.")
        |> redirect(to: ~p"/posts/#{post}")

      {:error, %Ecto.Changeset{} = changeset} ->
        render(conn, "edit.html",
          post: post,
          changeset: changeset,
          tags_input: Map.get(post_params, "tags", "")
        )
    end
  end

  def delete(conn, %{"id" => id}) do
    post =
      Blogs.query_posts()
      |> Blogs.maybe_filter_posts_by_blog(conn.assigns[:blog])
      |> Blogs.select_post!(id)

    {:ok, _post} = Blogs.delete_post(post)

    conn
    |> put_flash(:info, "Post deleted successfully.")
    |> redirect(to: ~p"/posts")
  end

  defp put_blog_assign(conn, _opts), do: maybe_set_blog(conn)

  defp tag_cloud_for_blog(nil), do: []

  defp tag_cloud_for_blog(%Blogs.Blog{} = blog) do
    blog
    |> ExJagaimoBlog.Tags.list_ranked_tags_by_blog()
    |> ExJagaimoBlog.Tags.normalize_tag_sizes()
    |> ExJagaimoBlog.Tags.sort_tag_sizes_by_name()
  end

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

  defp require_blog_author(conn, _opts) do
    if Blogs.author?(conn.assigns.current_scope.user, conn.assigns.blog) do
      conn
    else
      conn
      |> put_status(:forbidden)
      |> put_view(ExJagaimoBlogWeb.ErrorHTML)
      |> render("403.html")
      |> halt()
    end
  end
end
