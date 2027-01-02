defmodule ExJagaimoBlogWeb.PostController do
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Comments
  alias ExJagaimoBlog.Blogs.PostHistory
  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.RelatedPosts
  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.TimeZones
  alias ExJagaimoBlog.WebSub
  alias ExJagaimoBlogWeb.CommonViewHelpers
  alias ExJagaimoBlogWeb.Helpers.SocialCardHelper
  import ExJagaimoBlogWeb.Helpers.BlogHelper
  import ExJagaimoBlogWeb.UserAuth, only: [require_authenticated_user: 2]

  @author_actions [
    :new,
    :edit,
    :preview,
    :share,
    :stop_sharing,
    :update,
    :delete,
    :unpublish,
    :pin,
    :unpin,
    :autosave,
    :discard_autosave,
    :cancel_schedule,
    :history,
    :revision,
    :restore,
    :drafts
  ]

  plug :put_blog_assign

  plug :require_blog when action in @author_actions

  plug :require_authenticated_user when action in @author_actions

  plug :require_blog_author when action in @author_actions

  plug :reject_when_readonly
       when action in [
              :new,
              :share,
              :stop_sharing,
              :update,
              :delete,
              :unpublish,
              :pin,
              :unpin,
              :autosave,
              :discard_autosave,
              :cancel_schedule,
              :restore
            ]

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
      |> Blogs.only_published()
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
            ids_with_related: RelatedPosts.ids_with_any(paginated_posts.entries),
            years: Blogs.list_post_years_for_blog(conn.assigns[:blog]),
            tag_cloud: tag_cloud_for_blog(conn.assigns[:blog]),
            feed_url: ExJagaimoBlogWeb.PostHTML.archive_atom_self_url(conn)
          })

        conn
        |> assign(:social_card, SocialCardHelper.for_website(conn, conn.assigns[:title]))
        |> render("index.html", assigns)
    end
  end

  def show(conn, %{"id" => id} = params) do
    ymd = params |> convert_date_params_to_fields()

    query =
      Blogs.query_posts()
      |> Blogs.only_published()
      |> Blogs.preload_post_associations()
      |> Blogs.maybe_filter_posts_by_blog(conn.assigns[:blog])
      |> Blogs.maybe_filter_post_by_year_month_day(ymd)
      |> Blogs.select_post(id)

    with nil <- Repo.one(query),
         %{} = post <- Blogs.get_published_post_by_slug(conn.assigns[:blog], id) do
      # The address has a date the post doesn't.
      conn
      |> put_status(:moved_permanently)
      |> redirect(to: CommonViewHelpers.permalink_path(conn, post))
    else
      nil -> raise Ecto.NoResultsError, queryable: query
      post -> show_post(conn, post)
    end
  end

  defp show_post(conn, post) do
    {older_post, newer_post} = Blogs.adjacent_posts(post)

    conn
    |> assign(:social_card, SocialCardHelper.for_post(conn, post))
    |> render("show.html",
      post: post,
      older_post: older_post,
      newer_post: newer_post,
      related_posts: RelatedPosts.list(post),
      comments: comments_for(conn, post),
      title: post.title
    )
  end

  defp comments_for(conn, post) do
    if ExJagaimoBlogWeb.CommonViewHelpers.can_manage_posts?(conn),
      do: Comments.list_all(post),
      else: Comments.list_approved(post)
  end

  def feed(conn, _params) do
    posts = Blogs.feed_posts_for_blog(conn.assigns[:blog])

    render(conn, "feed.atom", posts: posts, blog: conn.assigns[:blog])
  end

  # Immediately creates a real draft row and redirects into its edit
  # page, rather than rendering a separate "new post" form -- this gives
  # every draft a real post_id from the very first keystroke (for
  # post_embed image uploads and autosave both), instead of the
  # page-load-scoped draft_token the previous design used.
  def new(conn, _params) do
    {:ok, post} =
      Blogs.create_draft_post(conn.assigns.blog.id, conn.assigns.current_scope.user.id)

    redirect(conn, to: ~p"/posts/#{post}/edit")
  end

  def edit(conn, %{"id" => id}) do
    post =
      Blogs.query_posts()
      |> Blogs.preload_post_associations()
      |> Blogs.maybe_filter_posts_by_blog(conn.assigns[:blog])
      |> Blogs.select_post!(id)

    unsaved = PostHistory.unsaved_changes(post, conn.assigns.current_scope.user)
    changeset = Blogs.change_post(post, Map.take(unsaved || %{}, [:title, :story]))

    render(conn, "edit.html",
      post: post,
      changeset: changeset,
      unsaved: unsaved,
      tags_input: Enum.map_join(post.tags, ", ", & &1.name),
      title: edit_post_title(post)
    )
  end

  def preview(conn, %{"id" => id}) do
    post =
      Blogs.query_posts()
      |> Blogs.preload_post_associations()
      |> Blogs.maybe_filter_posts_by_blog(conn.assigns[:blog])
      |> Blogs.select_post!(id)

    if post.status == "draft" do
      render(conn, "preview.html", post: post, title: gettext("Draft preview"))
    else
      redirect(conn, to: CommonViewHelpers.permalink_path(conn, post))
    end
  end

  def share(conn, %{"id" => id}) do
    {:ok, post} = conn |> get_draft!(id) |> Blogs.share_draft()
    redirect(conn, to: ~p"/posts/#{post}/preview")
  end

  def stop_sharing(conn, %{"id" => id}) do
    {:ok, post} = conn |> get_draft!(id) |> Blogs.stop_sharing_draft()

    conn
    |> put_flash(:info, gettext("The private link no longer works."))
    |> redirect(to: ~p"/posts/#{post}/preview")
  end

  defp get_draft!(conn, id) do
    Blogs.query_posts()
    |> Blogs.only_drafts()
    |> Blogs.maybe_filter_posts_by_blog(conn.assigns.blog)
    |> Blogs.select_post!(id)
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

    case save_post(post, post_params, conn) do
      {:ok, %{status: "draft"} = post} ->
        Images.enqueue_removed_post_embeds(conn.assigns.blog, post.story, post_id: post.id)

        conn
        |> put_flash(
          :info,
          gettext("This post will be published on %{time}.",
            time: CommonViewHelpers.scheduled_time(post, conn.assigns.blog)
          )
        )
        |> redirect(to: ~p"/posts/#{post}/preview")

      {:ok, post} ->
        Images.enqueue_removed_post_embeds(conn.assigns.blog, post.story, post_id: post.id)
        WebSub.ping_feeds_async(conn.assigns.blog)

        conn
        |> put_flash(:info, "Post updated successfully.")
        |> redirect(to: CommonViewHelpers.permalink_path(conn, post))

      {:error, %Ecto.Changeset{} = changeset} ->
        render(conn, "edit.html",
          post: post,
          changeset: changeset,
          tags_input: Map.get(post_params, "tags", ""),
          title: edit_post_title(post)
        )
    end
  end

  # A scheduled post keeps its time unless the editor asks for something else.
  defp save_post(%{status: "draft"} = post, %{"when" => "later"} = params, conn) do
    at =
      case TimeZones.from_local(params["scheduled_at"], conn.assigns.blog.time_zone) do
        {:ok, at} -> at
        :error -> nil
      end

    Blogs.schedule_post(post, params, at, conn.assigns.current_scope.user)
  end

  defp save_post(%{status: "draft", scheduled_at: %{} = at} = post, params, conn)
       when not is_map_key(params, "when"),
       do: Blogs.schedule_post(post, params, at, conn.assigns.current_scope.user)

  defp save_post(post, params, conn),
    do: Blogs.update_post(post, params, conn.assigns.current_scope.user)

  def cancel_schedule(conn, %{"id" => id}) do
    {:ok, post} = conn |> get_draft!(id) |> Blogs.cancel_schedule()

    conn
    |> put_flash(:info, gettext("This post is no longer scheduled. It's still a draft."))
    |> redirect(to: ~p"/posts/#{post}/edit")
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

  def unpublish(conn, %{"id" => id}) do
    {:ok, _post} = conn |> get_published_post!(id) |> Blogs.unpublish_post()
    WebSub.ping_feeds_async(conn.assigns.blog)

    conn
    |> put_flash(
      :info,
      gettext("Post unpublished. It's now a draft; saving it from the editor publishes it again.")
    )
    |> redirect(to: ~p"/posts/drafts")
  end

  def pin(conn, %{"id" => id}) do
    :ok = conn |> get_published_post!(id) |> Blogs.pin_post()

    conn
    |> put_flash(:info, gettext("Post pinned to the front page."))
    |> redirect(to: ~p"/")
  end

  def unpin(conn, %{"id" => id}) do
    :ok = conn |> get_published_post!(id) |> Blogs.unpin_post()

    conn
    |> put_flash(:info, gettext("Post unpinned."))
    |> redirect(to: ~p"/")
  end

  defp get_published_post!(conn, id) do
    Blogs.query_posts()
    |> Blogs.only_published()
    |> Blogs.maybe_filter_posts_by_blog(conn.assigns.blog)
    |> Blogs.select_post!(id)
  end

  # Background autosave while drafting or editing -- no flash, no redirect, no search reindex, and title/story
  # aren't required (see Blogs.autosave_post/2). JSON response only
  # because this is called from assets/js/tiptap_editor.js's debounced
  # fetch(), not a form submission.
  def autosave(conn, %{"id" => id, "post" => post_params}) do
    post =
      Blogs.query_posts()
      |> Blogs.maybe_filter_posts_by_blog(conn.assigns[:blog])
      |> Blogs.select_post!(id)

    case Blogs.autosave_post(post, post_params, conn.assigns.current_scope.user) do
      {:ok, _post} ->
        json(conn, %{ok: true})

      {:error, %Ecto.Changeset{}} ->
        conn |> put_status(:unprocessable_entity) |> json(%{ok: false})
    end
  end

  def discard_autosave(conn, %{"id" => id}) do
    post = get_blog_post!(conn, id)
    PostHistory.discard_unsaved_changes(post, conn.assigns.current_scope.user)
    redirect(conn, to: ~p"/posts/#{post}/edit")
  end

  def history(conn, %{"id" => id}) do
    post = get_blog_post!(conn, id)

    revisions = PostHistory.list(post)

    render(conn, "history.html",
      post: post,
      revisions: revisions,
      current: Enum.find(revisions, &PostHistory.current?(&1, post)),
      title: gettext("History")
    )
  end

  def revision(conn, %{"id" => id, "revision_id" => revision_id}) do
    post = get_blog_post!(conn, id)
    revision = PostHistory.get!(post, revision_id)

    render(conn, "revision.html",
      post: post,
      revision: revision,
      current: PostHistory.current?(revision, post),
      title: gettext("Earlier version")
    )
  end

  def restore(conn, %{"id" => id, "revision_id" => revision_id}) do
    post = get_blog_post!(conn, id)
    revision = PostHistory.get!(post, revision_id)

    case Blogs.restore_post(post, revision, conn.assigns.current_scope.user) do
      {:ok, %{status: "draft"} = post} ->
        conn |> put_restored_flash() |> redirect(to: ~p"/posts/#{post}/preview")

      {:ok, post} ->
        WebSub.ping_feeds_async(conn.assigns.blog)
        conn |> put_restored_flash() |> redirect(to: CommonViewHelpers.permalink_path(conn, post))

      {:error, %Ecto.Changeset{}} ->
        conn
        |> put_flash(
          :error,
          gettext("A published post needs a title and a story, and this version is missing one.")
        )
        |> redirect(to: ~p"/posts/#{post}/history/#{revision}")
    end
  end

  defp put_restored_flash(conn), do: put_flash(conn, :info, gettext("Earlier version restored."))

  defp get_blog_post!(conn, id) do
    Blogs.query_posts()
    |> Blogs.maybe_filter_posts_by_blog(conn.assigns.blog)
    |> Blogs.select_post!(id)
  end

  # "My Drafts": a logged-in author's own not-yet-published posts for
  # this blog.
  def drafts(conn, _params) do
    posts =
      Blogs.list_draft_posts_for_user(conn.assigns.blog.id, conn.assigns.current_scope.user.id)

    render(conn, "drafts.html", posts: posts, title: gettext("My drafts"))
  end

  defp put_blog_assign(conn, _opts), do: maybe_set_blog(conn)

  defp reject_when_readonly(conn, _opts),
    do: ExJagaimoBlogWeb.Plugs.ReadonlyGuard.reject_if_enabled(conn, ~p"/posts")

  defp edit_post_title(%{title: title}) when title in [nil, ""], do: gettext("New post")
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
