defmodule ExJagaimoBlog.Blogs do
  @moduledoc """
  The Posts context.
  """

  import Ecto.Query, warn: false
  alias ExJagaimoBlog.Blogs.PublishWorker
  alias ExJagaimoBlog.Repo

  alias ExJagaimoBlog.Accounts.User
  alias ExJagaimoBlog.Blogs.Authorship
  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.Blogs.PostHistory
  alias ExJagaimoBlog.Blogs.PostRevision
  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.WebSub
  alias ExJagaimoBlog.Pages.Page
  alias ExJagaimoBlog.RelatedPosts
  alias ExJagaimoBlog.SocialCards
  alias ExJagaimoBlog.Summaries
  alias ExJagaimoBlog.Tags

  @domain_opts %{
    optional_suffixes: nil
  }

  def list_blogs() do
    Repo.all(Blog)
  end

  @doc """
  Whether the given user has an authorship for the given blog, i.e. is
  allowed to create, edit, and delete that blog's posts.
  """
  def author?(%User{id: user_id}, %Blog{id: blog_id}) do
    Repo.exists?(from a in Authorship, where: a.user_id == ^user_id and a.blog_id == ^blog_id)
  end

  def author?(_user, _blog), do: false

  @doc """
  Whether `user` may see and change `blog`'s settings: its authors and site
  admins can. Anyone can register an account, so being logged in isn't enough.
  """
  def can_manage?(%User{is_admin: true}, %Blog{}), do: true
  def can_manage?(user, blog), do: author?(user, blog)

  @doc "The blogs whose settings `user` may see and change."
  def list_manageable_blogs(%User{is_admin: true}), do: list_blogs()
  def list_manageable_blogs(%User{} = user), do: list_authored_blogs(user)

  @doc """
  Gets the user with the given id, raising unless they have an
  authorship for the given blog.
  """
  def get_author!(user_id, %Blog{id: blog_id}) do
    from(u in User,
      join: a in Authorship,
      on: a.user_id == u.id,
      where: u.id == ^user_id and a.blog_id == ^blog_id
    )
    |> Repo.one!()
  end

  @doc """
  Lists the blogs the given user has an authorship for.
  """
  def list_authored_blogs(%User{id: user_id}) do
    Repo.all(
      from b in Blog,
        join: a in Authorship,
        on: a.blog_id == b.id,
        where: a.user_id == ^user_id
    )
  end

  def get_blog_by_host(host, domain_opts \\ []) do
    query_blogs_by_host(host, domain_opts)
    |> Repo.one()
  end

  def query_blogs_by_host(host, domain_opts) do
    opts = Enum.into(domain_opts, @domain_opts)

    # Search for either the actual host name or use the current hostname minus
    # any optional suffixes.
    candidate_hosts =
      [
        host
        | Enum.map(opts.optional_suffixes || [], fn suffix ->
            String.replace_trailing(host, suffix, "")
          end)
      ]
      |> Enum.uniq()

    from b in Blog, where: b.host in ^candidate_hosts
  end

  @doc """
  Returns the list of posts.

  ## Examples

      iex> list_posts()
      [%Post{}, ...]

  """
  def list_posts do
    Repo.all(Post)
  end

  def list_latest_posts_for_blog(blog, count \\ 20) do
    query_posts()
    |> only_published()
    |> preload_post_associations()
    |> reverse_chronological()
    |> filter_posts_by_blog(blog)
    |> limit(^count)
    |> Repo.all()
  end

  @doc "Whether readers of the blog can come across an embedded YouTube video."
  def has_youtube_videos?(%Blog{id: id}) do
    posts = from p in Post, where: p.blog_id == ^id and p.status == "published"
    pages = from p in Page, where: p.blog_id == ^id and p.published

    authors =
      from u in User, join: a in Authorship, on: a.user_id == u.id, where: a.blog_id == ^id

    Enum.any?([posts, pages, authors], &Repo.exists?(where(&1, [item], item.has_youtube_video)))
  end

  @doc "The posts pinned to the blog's landing page, most recently pinned first."
  def list_pinned_posts(%Blog{} = blog) do
    query_posts()
    |> only_published()
    |> filter_posts_by_blog(blog)
    |> where([post], not is_nil(post.pinned_at))
    |> preload_post_associations([:blog, :images])
    |> order_by([post], desc: post.pinned_at)
    |> Repo.all()
  end

  def pin_post(%Post{status: "published"} = post), do: set_pinned_at(post, DateTime.utc_now())
  def unpin_post(%Post{} = post), do: set_pinned_at(post, nil)

  # Leaves `updated_at` alone, because the post itself hasn't changed.
  defp set_pinned_at(%Post{id: id}, time) do
    Repo.update_all(from(p in Post, where: p.id == ^id), set: [pinned_at: time])
    :ok
  end

  def query_posts() do
    from(post in Post)
  end

  @doc """
  Restricts a post query to published posts only -- every public listing/
  show/feed path needs this; a draft is only ever reachable through its
  own edit page (see `ExJagaimoBlogWeb.PostController.edit/2`).
  """
  def only_published(post_query) do
    from post in post_query, where: post.status == "published"
  end

  def only_drafts(post_query), do: from(post in post_query, where: post.status == "draft")

  @doc """
  Returns the latest posts for a feed, filtered by blog when one is given.

  Unlike `list_latest_posts_for_blog/2`, `blog` may be `nil` (for a host with
  no matching blog), in which case posts across every blog are returned.
  """
  def feed_posts_for_blog(blog, count \\ 20) do
    query_posts()
    |> only_published()
    |> preload_post_associations()
    |> reverse_chronological()
    |> maybe_filter_post_by_blog(blog)
    |> limit(^count)
    |> Repo.all()
  end

  @doc """
  The published posts just before and after `post` on its blog, as
  `{older, newer}`. Either is `nil` at the end of the list.
  """
  def adjacent_posts(%Post{id: id, blog_id: blog_id, publish_at: %DateTime{}}) do
    # Compared in the database, because imported posts are stored with fractions
    # of a second that loading them drops.
    posts =
      query_posts()
      |> only_published()
      |> join(:inner, [], current in Post, on: current.id == ^id)
      |> where([post], post.blog_id == ^blog_id)
      |> select([post], struct(post, [:id, :slug, :title, :publish_at, :time_zone]))
      |> limit(1)

    older =
      posts
      |> where(
        [p, current],
        p.publish_at < current.publish_at or
          (p.publish_at == current.publish_at and p.id < current.id)
      )
      |> order_by([p], desc: p.publish_at, desc: p.id)

    newer =
      posts
      |> where(
        [p, current],
        p.publish_at > current.publish_at or
          (p.publish_at == current.publish_at and p.id > current.id)
      )
      |> order_by([p], asc: p.publish_at, asc: p.id)

    {Repo.one(older), Repo.one(newer)}
  end

  def adjacent_posts(%Post{}), do: {nil, nil}

  @doc "Every published post of `blog`, with only the fields a sitemap needs."
  def list_sitemap_posts(%Blog{} = blog) do
    query_posts()
    |> only_published()
    |> reverse_chronological()
    |> filter_posts_by_blog(blog)
    |> where([post], not is_nil(post.publish_at))
    |> select([post], struct(post, [:id, :slug, :publish_at, :time_zone, :updated_at]))
    |> Repo.all()
  end

  @doc "Ids of the authors who have a page on `blog` with at least one post."
  def list_sitemap_author_ids(%Blog{id: blog_id}) do
    Repo.all(
      from a in Authorship,
        join: p in Post,
        on: p.user_id == a.user_id and p.blog_id == a.blog_id,
        where: a.blog_id == ^blog_id and p.status == "published",
        distinct: true,
        select: a.user_id
    )
  end

  @doc """
  Finishes a composed post query for a feed: caps it to `count` entries
  and fetches them. Used for the archive page's atom feed, which applies
  the same date/tag filters as its html view but isn't paginated.
  """
  def take_posts(post_query, count \\ 20) do
    post_query
    |> limit(^count)
    |> Repo.all()
  end

  def preload_post_associations(post_query, preload_argument \\ [:blog, :images, :tags, :user]) do
    from post in post_query, preload: ^preload_argument
  end

  def filter_posts_by_blog(post_query, %Blog{} = blog) do
    from post in post_query, where: post.blog_id == ^blog.id
  end

  def filter_posts_by_user(post_query, %User{} = user) do
    from post in post_query, where: post.user_id == ^user.id
  end

  def reverse_chronological(query) do
    from post in query, order_by: [desc: :publish_at]
  end

  def maybe_filter_post_by_blog(post_query, %Blog{id: blog_id}) do
    from post in post_query, where: post.blog_id == ^blog_id
  end

  def maybe_filter_post_by_blog(post_query, nil) do
    post_query
  end

  def maybe_filter_posts_by_tag_names(post_query, nil), do: post_query
  def maybe_filter_posts_by_tag_names(post_query, []), do: post_query

  def maybe_filter_posts_by_tag_names(post_query, [_ | _] = tag_names) do
    from post in post_query,
      where:
        post.id in subquery(
          from ptsub in query_posts_with_every_tag_name(tag_names), select: ptsub.id
        )
  end

  def query_posts_with_every_tag_name([_ | _] = tag_names) do
    from ptsub in Post,
      inner_join: tag in assoc(ptsub, :tags),
      where: tag.name in ^tag_names,
      group_by: [ptsub.id],
      having: count(tag.name) == ^length(tag_names)
  end

  # Part of the date a post shows, which is the one in its own time zone.
  defmacrop date_part(part, post) do
    quote do
      fragment(
        "date_part(?, (? at time zone 'UTC') at time zone coalesce(?, 'UTC'))::int",
        unquote(part),
        unquote(post).publish_at,
        unquote(post).time_zone
      )
    end
  end

  def maybe_filter_post_by_year_month_day(post_query, %{} = ymd) do
    post_query
    |> maybe_filter_post_by_year(Map.get(ymd, :year))
    |> maybe_filter_post_by_month(Map.get(ymd, :month))
    |> maybe_filter_post_by_day(Map.get(ymd, :day))
  end

  def maybe_filter_post_by_year(post_query, nil), do: post_query

  def maybe_filter_post_by_year(post_query, year) do
    from post in post_query, where: date_part("year", post) == ^year
  end

  def maybe_filter_post_by_month(post_query, nil), do: post_query

  def maybe_filter_post_by_month(post_query, month) do
    from post in post_query, where: date_part("month", post) == ^month
  end

  def maybe_filter_post_by_day(post_query, nil), do: post_query

  def maybe_filter_post_by_day(post_query, day) do
    from post in post_query, where: date_part("day", post) == ^day
  end

  @doc """
  Returns the distinct years (as integers, descending) that have at least
  one post, for populating a year/month/day archive filter.
  """
  def list_post_years_for_blog(blog) do
    query_posts()
    |> maybe_filter_post_by_blog(blog)
    |> select([post], date_part("year", post))
    |> distinct(true)
    |> order_by([post], desc: date_part("year", post))
    |> Repo.all()
  end

  @default_pagination %{
    page_count: 0,
    page_size: 10,
    page: 1,
    entries: 0,
    offset: 0,
    count: 0
  }

  def paginate(post_query, options \\ []) do
    pagination =
      %{page_size: page_size, page: current_page} = Enum.into(options, @default_pagination)

    count = Repo.aggregate(post_query, :count, :id)
    offset = (current_page - 1) * page_size
    page_count = trunc(count / page_size) + 1

    posts =
      from(post in post_query)
      |> offset(^offset)
      |> limit(^page_size)
      |> Repo.all()

    %{pagination | entries: posts, offset: offset, page_count: page_count, count: count}
  end

  @doc """
  Gets a single post.

  Raises `Ecto.NoResultsError` if the Post does not exist.

  ## Examples

      iex> get_post!(123)
      %Post{}

      iex> get_post!(456)
      ** (Ecto.NoResultsError)

  """
  def get_post!(id), do: Repo.get!(Post, id)

  # Matched by slug for a normal post. A never-published draft has no
  # slug yet (see Post.maybe_put_slug/1), so it's reached via its raw
  # numeric id instead -- the same fallback Phoenix.Param.to_param/1
  # already produces for a post with neither slug nor alternate_id.
  def select_post(query, id) do
    case Integer.parse(id) do
      {int_id, ""} ->
        from post in query, where: post.slug == ^id or post.id == ^int_id

      :error ->
        from post in query, where: post.slug == ^id
    end
  end

  def select_post!(query, id) do
    select_post(query, id)
    |> Repo.one!()
  end

  @doc """
  The one published post on `blog` with this slug, whatever its date, or `nil`.
  """
  def get_published_post_by_slug(%Blog{} = blog, slug) do
    query_posts()
    |> only_published()
    |> filter_posts_by_blog(blog)
    |> where([post], post.slug == ^slug)
    |> limit(2)
    |> Repo.all()
    |> case do
      [post] -> post
      _none_or_several -> nil
    end
  end

  def get_published_post_by_slug(nil, _slug), do: nil

  def maybe_filter_posts_by_blog(query, %Blog{id: blog_id}) do
    from post in query, where: post.blog_id == ^blog_id
  end

  def maybe_filter_posts_by_blog(query, nil), do: query

  @doc """
  Creates a brand-new draft post (status "draft", blank title/story) --
  called the instant an author starts a new post (see
  `ExJagaimoBlogWeb.PostController.new/2`), so there's a real `post_id`
  for `post_embed` image uploads and for autosave from the very first
  keystroke.
  """
  def create_draft_post(blog_id, user_id) do
    %Post{}
    |> Post.draft_changeset(%{blog_id: blog_id, user_id: user_id})
    |> Repo.insert()
  end

  @doc """
  Keeps in-progress edits, as the editor sends them while someone is typing
  (see `assets/js/tiptap_editor.js`). A title and story aren't required.

  A draft is updated. A published or scheduled post stays as it is, and the
  changes wait in its history until they're saved: see
  `PostHistory.unsaved_changes/2`.
  """
  def autosave_post(post, attrs, editor \\ nil)

  def autosave_post(%Post{status: "draft", scheduled_at: nil} = post, attrs, editor) do
    {tag_names, attrs} = pop_tag_names(attrs)

    post
    |> Repo.preload(:tags)
    |> Post.draft_changeset(attrs)
    |> maybe_put_tags_assoc(tag_names)
    |> PostHistory.update(user: editor, saved: false)
  end

  def autosave_post(%Post{} = post, attrs, editor),
    do: PostHistory.keep_unsaved_changes(post, attrs, editor)

  @doc """
  Updates a post via the explicit Save/Publish action: requires title/
  story, promotes a still-drafting post to "published" (see
  `Post.publish_changeset/2`), and reindexes it for search.

  ## Examples

      iex> update_post(post, %{field: new_value})
      {:ok, %Post{}}

      iex> update_post(post, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_post(%Post{} = post, attrs, editor \\ nil) do
    {tag_names, attrs} = pop_tag_names(attrs)

    post
    |> Repo.preload(:tags)
    |> Post.publish_changeset(attrs)
    |> maybe_put_tags_assoc(tag_names)
    |> PostHistory.update(user: editor, saved: true)
    |> after_publishing()
  end

  defp after_publishing(result) do
    result
    |> index_post_for_search()
    |> enqueue_summary()
    |> refresh_related_posts()
  end

  @doc """
  Saves a draft and plans for it to be published at `at`. Nothing is announced
  until then.
  """
  def schedule_post(%Post{status: "draft"} = post, attrs, at, editor \\ nil) do
    {tag_names, attrs} = pop_tag_names(attrs)

    changeset =
      post
      |> Repo.preload(:tags)
      |> Post.schedule_changeset(attrs, at)
      |> maybe_put_tags_assoc(tag_names)

    Repo.transaction(fn ->
      case PostHistory.update(changeset, user: editor, saved: true) do
        {:ok, post} ->
          %{post_id: post.id}
          |> PublishWorker.new(scheduled_at: post.scheduled_at)
          |> Oban.insert!()

          post

        {:error, changeset} ->
          Repo.rollback(changeset)
      end
    end)
  end

  @doc "Makes a scheduled post an ordinary draft again."
  def cancel_schedule(%Post{} = post),
    do: post |> Post.cancel_schedule_changeset() |> Repo.update()

  @doc """
  Publishes a scheduled post whose time has come, then does everything that
  publishing it by hand does, including telling subscribers.
  """
  def publish_scheduled_post(id) do
    result =
      Repo.transaction(fn ->
        post = Repo.one(from p in Post, where: p.id == ^id, lock: "FOR UPDATE")

        with :due <- due(post),
             {:error, changeset} <- post |> Post.publish_scheduled_changeset() |> Repo.update(),
             do: Repo.rollback(changeset)
      end)

    case result do
      {:ok, {:ok, post}} ->
        post = Repo.preload(post, [:blog, :tags])
        WebSub.ping_feeds_async(post.blog)
        after_publishing({:ok, post})

      {:ok, not_due} ->
        not_due

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  defp due(%Post{status: "draft", scheduled_at: %DateTime{} = at}) do
    case DateTime.diff(at, DateTime.utc_now(), :millisecond) do
      left when left > 0 -> {:early, ceil(left / 1000)}
      _ -> :due
    end
  end

  defp due(_post), do: :not_scheduled

  @doc """
  Puts a post's title, story and summary back to an earlier version, which
  becomes its newest one. A draft stays a draft.
  """
  def restore_post(%Post{id: id} = post, %PostRevision{post_id: id} = revision, editor) do
    attrs = Map.take(revision, [:title, :story, :summary])

    case post do
      %{status: "draft", scheduled_at: nil} ->
        post |> Post.draft_changeset(attrs) |> PostHistory.update(user: editor, saved: true)

      %{status: "draft", scheduled_at: at} ->
        schedule_post(post, attrs, at, editor)

      _published ->
        update_post(post, attrs, editor)
    end
  end

  @doc "Makes a draft's private link, keeping the one it has."
  def share_draft(%Post{status: "draft", share_token: nil} = post) do
    token = 24 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
    post |> Ecto.Changeset.change(share_token: token) |> Repo.update()
  end

  def share_draft(%Post{status: "draft"} = post), do: {:ok, post}

  @doc "Ends a draft's private link."
  def stop_sharing_draft(%Post{} = post),
    do: post |> Ecto.Changeset.change(share_token: nil) |> Repo.update()

  @doc "The post on `blog` with the given private link, whether or not it's been published since."
  def get_shared_post!(blog, token) do
    blog_id = blog && blog.id

    from(post in Post, where: post.share_token == ^token)
    |> where([post], post.blog_id == ^(blog_id || 0))
    |> preload_post_associations()
    |> Repo.one!()
  end

  @doc "Returns a published post to draft, and removes it from search."
  def unpublish_post(%Post{} = post) do
    with {:ok, post} <- post |> Post.unpublish_changeset() |> Repo.update() do
      ExJagaimoBlog.Search.delete_post_async(post.id)
      refresh_related_posts({:ok, post})
    end
  end

  @doc """
  Fills in `social_image_url` (from `ExJagaimoBlog.SocialCards`' auto-generation)
  for any post missing it, without touching status, publish_at, or an existing
  value -- safe to run repeatedly. Leaves `summary` alone: that field is only for
  what an author wrote, and a value there stops a summary being generated.
  """
  def backfill_social_card_fields do
    from(post in Post, where: is_nil(post.social_image_url))
    |> Repo.all()
    |> Enum.each(&backfill_post_social_card_fields/1)
  end

  defp backfill_post_social_card_fields(post) do
    attrs =
      %{}
      |> maybe_put_generated(:social_image_url, post.social_image_url, fn ->
        SocialCards.pick_representative_image_url(post)
      end)

    if map_size(attrs) > 0 do
      post
      |> Post.draft_changeset(attrs)
      |> Repo.update()
    end
  end

  defp maybe_put_generated(attrs, _key, existing, _fun) when existing not in [nil, ""], do: attrs

  defp maybe_put_generated(attrs, key, _existing, fun) do
    case fun.() do
      nil -> attrs
      "" -> attrs
      value -> Map.put(attrs, key, value)
    end
  end

  @doc """
  Blanks each `summary` that is just the post's own truncated text, as an earlier
  version of `backfill_social_card_fields/0` stored it. Cards look the same
  afterwards, and the posts become eligible for a generated summary. Returns how
  many were cleared.
  """
  def clear_backfilled_summaries do
    ids =
      from(post in Post, where: not is_nil(post.summary))
      |> Repo.all()
      |> Enum.filter(&(&1.summary == SocialCards.generate_summary(&1)))
      |> Enum.map(& &1.id)

    {count, _} =
      Repo.update_all(from(post in Post, where: post.id in ^ids), set: [summary: nil])

    count
  end

  @doc """
  Lists a user's own draft (unpublished) posts for a blog, for the "My Drafts"
  page: scheduled ones first, then the most recently updated.
  """
  def list_draft_posts_for_user(blog_id, user_id) do
    query_posts()
    |> where(
      [post],
      post.blog_id == ^blog_id and post.user_id == ^user_id and post.status == "draft"
    )
    |> order_by([post], asc_nulls_last: post.scheduled_at, desc: post.updated_at)
    |> Repo.all()
  end

  # Distinguishes "attrs never mentioned tags at all" (:not_present --
  # e.g. tiptap_editor.js's autosave request, which only ever sends
  # title/story) from "attrs explicitly set tags to blank" (a real
  # request, via maybe_put_tags_assoc/2 below, to clear every tag) --
  # autosave must never silently wipe a post's tags just because the
  # request that triggered it had nothing to do with tags.
  defp pop_tag_names(attrs) do
    cond do
      Map.has_key?(attrs, "tags") ->
        {tags_param, attrs} = Map.pop(attrs, "tags")
        {Tags.parse_tag_names(tags_param), attrs}

      Map.has_key?(attrs, :tags) ->
        {tags_param, attrs} = Map.pop(attrs, :tags)
        {Tags.parse_tag_names(tags_param), attrs}

      true ->
        {:not_present, attrs}
    end
  end

  defp maybe_put_tags_assoc(changeset, :not_present), do: changeset

  defp maybe_put_tags_assoc(changeset, tag_names) do
    Ecto.Changeset.put_assoc(changeset, :tags, Tags.find_or_create_tags(tag_names))
  end

  defp index_post_for_search({:ok, %Post{} = post}) do
    post = Repo.preload(post, [:blog, :user])
    ExJagaimoBlog.Search.index_post_async(post)
    {:ok, post}
  end

  defp index_post_for_search(other), do: other

  defp enqueue_summary({:ok, %Post{} = post}) do
    Summaries.enqueue(post)
    {:ok, post}
  end

  defp enqueue_summary(other), do: other

  defp refresh_related_posts(result) do
    with {:ok, %Post{}} <- result, do: RelatedPosts.refresh_soon()
    result
  end

  @doc """
  Deletes a post.

  ## Examples

      iex> delete_post(post)
      {:ok, %Post{}}

      iex> delete_post(post)
      {:error, %Ecto.Changeset{}}

  """
  def delete_post(%Post{} = post) do
    result =
      Repo.transaction(fn ->
        from(pt in ExJagaimoBlog.Tags.PostTagging, where: pt.post_id == ^post.id)
        |> Repo.delete_all()

        case Repo.delete(post) do
          {:ok, post} -> post
          {:error, changeset} -> Repo.rollback(changeset)
        end
      end)

    with {:ok, %Post{id: post_id}} <- result do
      ExJagaimoBlog.Search.delete_post_async(post_id)
    end

    refresh_related_posts(result)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking post changes.

  ## Examples

      iex> change_post(post)
      %Ecto.Changeset{data: %Post{}}

  """
  def change_post(%Post{} = post, attrs \\ %{}) do
    Post.changeset(post, attrs)
  end

  alias ExJagaimoBlog.Blogs.Blog

  @doc """
  Gets a single blog.

  Raises if the Blog does not exist.

  ## Examples

      iex> get_blog!(123)
      %Blog{}

  """
  def get_blog!(id), do: Repo.get!(Blog, id)

  @doc """
  Creates a blog.

  ## Examples

      iex> create_blog(%{field: value})
      {:ok, %Blog{}}

      iex> create_blog(%{field: bad_value})
      {:error, ...}

  """
  @spec create_blog(map()) :: {:ok, %Blog{}} | {:error, Ecto.Changeset.t()}
  def create_blog(attrs \\ %{}) do
    %Blog{}
    |> Blog.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a blog.

  ## Examples

      iex> update_blog(blog, %{field: new_value})
      {:ok, %Blog{}}

      iex> update_blog(blog, %{field: bad_value})
      {:error, ...}

  """
  @spec update_blog(%Blog{}, map()) :: {:ok, %Blog{}} | {:error, Ecto.Changeset.t()}
  def update_blog(%Blog{} = blog, attrs) do
    blog
    |> Blog.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a Blog.

  ## Examples

      iex> delete_blog(blog)
      {:ok, %Blog{}}

      iex> delete_blog(blog)
      {:error, ...}

  """
  @spec delete_blog(%Blog{}) :: {:ok, %Blog{}} | {:error, Ecto.Changeset.t()}
  def delete_blog(%Blog{} = blog) do
    Repo.delete(blog)
  end

  @doc """
  Returns a data structure for tracking blog changes.

  ## Examples

      iex> change_blog(blog)
      %Todo{...}

  """

  def change_blog(%Blog{} = blog, attrs \\ %{}) do
    Blog.changeset(blog, attrs)
  end
end
