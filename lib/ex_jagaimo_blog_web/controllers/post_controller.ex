defmodule ExJagaimoBlogWeb.PostController do
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.Images
  import ExJagaimoBlogWeb.Helpers.BlogHelper
  import ExJagaimoBlogWeb.UserAuth, only: [require_authenticated_user: 2]

  plug :put_blog_assign
  plug :require_blog when action in [:new, :create, :edit, :update, :delete]
  plug :require_authenticated_user when action in [:new, :create, :edit, :update, :delete]
  plug :require_blog_author when action in [:new, :create, :edit, :update, :delete]
  plug :reject_when_readonly when action in [:create, :update, :delete]

  def index(conn, params) do
    atom_extension? = conn.path_info |> List.last() |> to_string() |> String.ends_with?(".atom")
    params = if atom_extension?, do: strip_atom_extension(params), else: params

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

    format = if atom_extension?, do: "atom", else: get_format(conn)

    case format do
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
            tag_cloud: tag_cloud_for_blog(conn.assigns[:blog]),
            feed_url: ExJagaimoBlogWeb.PostHTML.archive_atom_self_url(conn)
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

    render(conn, "new.html",
      changeset: changeset,
      draft_token: Ecto.UUID.generate(),
      title: gettext("New post")
    )
  end

  def create(conn, %{"post" => post_params} = params) do
    post_params =
      post_params
      |> Map.put("blog_id", conn.assigns.blog.id)
      |> Map.put("user_id", conn.assigns.current_scope.user.id)

    case Blogs.create_post(post_params) do
      {:ok, post} ->
        maybe_reassign_draft_post_embeds(post, params["draft_token"])
        Images.enqueue_removed_post_embeds(conn.assigns.blog, post.story, post_id: post.id)

        conn
        |> put_flash(:info, "Post created successfully.")
        |> redirect(to: ~p"/posts/#{post}")

      {:error, %Ecto.Changeset{} = changeset} ->
        render(conn, "new.html",
          changeset: changeset,
          tags_input: Map.get(post_params, "tags", ""),
          draft_token: params["draft_token"] || Ecto.UUID.generate(),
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
      tags_input: Enum.map_join(post.tags, ", ", & &1.name),
      title: edit_post_title(post)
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
        Images.enqueue_removed_post_embeds(conn.assigns.blog, post.story, post_id: post.id)

        conn
        |> put_flash(:info, "Post updated successfully.")
        |> redirect(to: ~p"/posts/#{post}")

      {:error, %Ecto.Changeset{} = changeset} ->
        render(conn, "edit.html",
          post: post,
          changeset: changeset,
          tags_input: Map.get(post_params, "tags", ""),
          title: edit_post_title(post)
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

  # Only a post created with a draft token could have any draft-scoped
  # post_embed images to reassign -- one submitted without a draft_token
  # param (shouldn't normally happen; new.html.heex always renders one)
  # has nothing to scope the reassignment query by, so there's nothing to
  # do (the post simply has no post_embed images yet).
  defp maybe_reassign_draft_post_embeds(post, draft_token) when is_binary(draft_token) do
    Images.reassign_draft_post_embeds(post, draft_token)
  end

  defp maybe_reassign_draft_post_embeds(_post, _draft_token), do: :ok

  defp put_blog_assign(conn, _opts), do: maybe_set_blog(conn)

  defp reject_when_readonly(conn, _opts),
    do: ExJagaimoBlogWeb.Plugs.ReadonlyGuard.reject_if_enabled(conn, ~p"/posts")

  defp edit_post_title(post), do: gettext("Edit post: %{post_title}", post_title: post.title)

  # A request for e.g. /archive/2010.atom or /archive/tags/Food.atom still
  # matches the existing :year/:month/:day/*tags routes - the trailing
  # ".atom" just rides along as part of whichever param captured the last
  # path segment, same as /archive.atom (route added explicitly, below)
  # rides along as an empty-params match with no year/month/day/tags at
  # all. Either way, that suffix has to come off before the value is
  # usable as a date or tag name.
  defp strip_atom_extension(params) do
    Map.new(params, fn
      {"tags", tags} when is_list(tags) -> {"tags", List.update_at(tags, -1, &strip_suffix/1)}
      {key, value} when key in ["year", "month", "day"] -> {key, strip_suffix(value)}
      pair -> pair
    end)
  end

  defp strip_suffix(value) when is_binary(value), do: String.replace_suffix(value, ".atom", "")
  defp strip_suffix(value), do: value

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
