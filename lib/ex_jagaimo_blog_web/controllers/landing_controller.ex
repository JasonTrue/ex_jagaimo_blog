defmodule ExJagaimoBlogWeb.LandingController do
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.RelatedPosts
  alias ExJagaimoBlogWeb.Helpers.SocialCardHelper
  import ExJagaimoBlogWeb.Helpers.BlogHelper

  def action(conn, _) do
    conn = maybe_set_blog(conn)
    args = [conn, conn.params]
    apply(__MODULE__, action_name(conn), args)
  end

  def index(%Plug.Conn{assigns: %{blog: %Blog{} = blog}} = conn, _params) do
    posts = Blogs.list_latest_posts_for_blog(blog, 6)

    tag_cloud =
      ExJagaimoBlog.Tags.list_ranked_tags_by_blog(blog)
      |> ExJagaimoBlog.Tags.normalize_tag_sizes()
      |> ExJagaimoBlog.Tags.sort_tag_sizes_by_name()

    {top_post, highlights} =
      case posts do
        [top_post | highlights] -> {top_post, highlights}
        _other -> {nil, []}
      end

    conn
    |> assign(:social_card, SocialCardHelper.for_website(conn, blog.name))
    |> render("index.html",
      top_post: top_post,
      offer_related: RelatedPosts.ids_with_any(List.wrap(top_post)) != [],
      highlights: highlights,
      pinned_posts: Blogs.list_pinned_posts(blog),
      title: blog.name,
      tag_cloud: tag_cloud
    )
  end

  def index(conn, _params) do
    conn
    |> put_flash(:info, gettext("This domain is not yet configured."))
    |> redirect(to: ~p"/blogs")
  end
end
