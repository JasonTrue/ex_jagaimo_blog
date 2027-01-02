defmodule ExJagaimoBlogWeb.CommonViewHelpers do
  @moduledoc """
    Common view functions
  """
  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Galleries
  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.Image
  alias ExJagaimoBlog.Pages
  alias ExJagaimoBlogWeb.Helpers.BlogHelper

  @doc """
  Whether the current session's logged-in user is allowed to create, edit,
  and delete posts for `conn.assigns[:blog]`, i.e. has an authorship for it.
  """
  def can_manage_posts?(conn) do
    with %{user: %{} = user} <- conn.assigns[:current_scope],
         %Blogs.Blog{} = blog <- conn.assigns[:blog] do
      Blogs.author?(user, blog)
    else
      _ -> false
    end
  end

  @doc "The published pages of `conn.assigns[:blog]`, for the site footer."
  def footer_pages(conn) do
    case conn.assigns[:blog] do
      %Blogs.Blog{} = blog -> Pages.list_published_pages(blog)
      _ -> []
    end
  end

  @doc "Whether the logged-in user may change `conn.assigns[:blog]`'s settings."
  def can_manage_blog?(conn) do
    with %{user: %{} = user} <- conn.assigns[:current_scope],
         %Blogs.Blog{} = blog <- conn.assigns[:blog] do
      Blogs.can_manage?(user, blog)
    else
      _ -> false
    end
  end

  @doc """
  One of `conn.assigns[:blog]`'s currently active hero images, chosen at
  random on every call (not pinned per blog or per session) -- `nil` when
  there's no active blog for this request, or it has no active hero image.
  """
  def random_active_hero_image(conn) do
    with %Blogs.Blog{} = blog <- conn.assigns[:blog],
         {:ok, gallery} <- Galleries.get_or_create_hero_gallery(blog.id),
         [_ | _] = heroes <- Images.active_images_for_gallery(gallery.id) do
      Enum.random(heroes)
    else
      _ -> nil
    end
  end

  @doc "The public url for `image`, on `conn.assigns[:blog]`'s bucket/CDN pattern."
  def hero_image_url(conn, %Image{} = image) do
    Images.public_url(image, conn.assigns.blog)
  end

  @doc """
  `conn.assigns[:blog]`'s active favicon image -- `nil` when there's no
  active blog for this request, or it has no active favicon (`favicon` is
  a single-active-image type, so there's 0 or 1).
  """
  def active_favicon_image(conn) do
    with %Blogs.Blog{} = blog <- conn.assigns[:blog] do
      Images.active_images_for(blog.id, "favicon") |> List.first()
    else
      _ -> nil
    end
  end

  @doc "The public url for `image`, on `conn.assigns[:blog]`'s bucket/CDN pattern."
  def favicon_url(conn, %Image{} = image) do
    Images.public_url(image, conn.assigns.blog)
  end

  @doc """
  The public url for `image`'s resized favicon variant at `size`, on
  `conn.assigns[:blog]`'s bucket/CDN pattern -- `nil` if that variant
  hasn't been generated yet (see `ExJagaimoBlog.Images.FaviconVariantsWorker`).
  """
  def favicon_variant_url(conn, %Image{} = image, size) when is_integer(size) do
    Images.variant_url(image, conn.assigns.blog, size)
  end

  @doc """
  A post's story, with its images set to load only when a reader scrolls near
  them. The first image is left alone unless `:lazy_first` is true, because
  it's often on screen straight away and waiting would make it appear later.

  Works on the text rather than parsing it, so old hand-written HTML comes out
  exactly as it was written.
  """
  def story_html(story, opts \\ []) do
    lazy? = Keyword.get(opts, :lazy_first, false)

    {html, _lazy?} =
      ~r/<img(?=[\s\/])[^>]*>/i
      |> Regex.split(story || "", include_captures: true)
      |> Enum.map_reduce(lazy?, &maybe_lazy_image/2)

    Phoenix.HTML.raw(html)
  end

  defp maybe_lazy_image(part, lazy?) do
    case Regex.run(~r/\A<img(?=[\s\/])/i, part) do
      nil -> {part, lazy?}
      [tag] -> {if(lazy?, do: lazy_image(part, tag), else: part), true}
    end
  end

  defp lazy_image(image, tag) do
    if image =~ ~r/\sloading\s*=/i,
      do: image,
      else: tag <> ~s( loading="lazy") <> binary_part(image, 4, byte_size(image) - 4)
  end

  def permalink_path(_conn, %Blogs.Post{slug: slug, publish_at: publish_at}) do
    "/archive/#{publish_at.year}/#{publish_at.month}/#{publish_at.day}/#{slug}"
  end

  def permalink_url(conn, %Blogs.Post{} = post) do
    absolute_url(conn, permalink_path(conn, post))
  end

  @doc """
  The public address of `path`: https on the blog's own host. The app sits
  behind a proxy, so the request itself always looks like plain http. Local
  dev/test addresses keep the request's own scheme, host and port.
  """
  def absolute_url(conn, path) do
    if BlogHelper.localtest_deployment?(conn.host),
      do: request_url(conn, path),
      else: "https://#{BlogHelper.blog_host(conn) || conn.host}#{path}"
  end

  @doc """
  The id of a feed or feed entry. Feed readers treat an entry with a new id as
  a new post, so this keeps the http form that ids have always had.
  """
  def feed_id(conn, path), do: request_url(%{conn | scheme: :http}, path)

  defp request_url(conn, path) do
    scheme = to_string(conn.scheme)
    port = if conn.port == URI.default_port(scheme), do: nil, else: conn.port

    %URI{scheme: scheme, host: conn.host, port: port, path: path}
    |> URI.to_string()
  end

  @doc """
  Escapes text for safe inclusion in XML element or attribute content.

  Plain `.eex` templates for non-HTML formats (such as our Atom feed) are
  compiled without Phoenix.HTML's auto-escaping, so this has to be explicit.
  """
  def xml_escape(nil), do: ""

  def xml_escape(text) do
    text
    |> to_string()
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
    |> String.replace("'", "&apos;")
  end
end
