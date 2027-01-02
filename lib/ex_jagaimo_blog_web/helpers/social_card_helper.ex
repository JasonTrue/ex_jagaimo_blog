defmodule ExJagaimoBlogWeb.Helpers.SocialCardHelper do
  @moduledoc """
  Builds the `%Card{}` struct that `ExJagaimoBlogWeb.CoreComponents.social_card_meta_tags/1`
  renders into OpenGraph/Twitter/Pinterest `<meta>` tags for a page.

  Three page shapes are supported, matching the three `og:type`s the
  blog actually has: `for_post/2` (`"article"`, a post show page),
  `for_website/2` (`"website"`, the landing page or an archive/index
  page), and `for_author/2` (`"profile"`, an author page).
  """

  use ExJagaimoBlogWeb, :verified_routes

  alias ExJagaimoBlog.Accounts.User
  alias ExJagaimoBlog.Blogs.{Blog, Post}
  alias ExJagaimoBlog.{Galleries, Images, Pages, SocialCards}
  alias ExJagaimoBlog.Pages.Page
  alias ExJagaimoBlogWeb.Helpers.BlogHelper
  import ExJagaimoBlogWeb.CommonViewHelpers, only: [absolute_url: 2, permalink_url: 2]

  defmodule Card do
    @moduledoc false
    @enforce_keys [:type, :title, :url]
    defstruct [
      :type,
      :title,
      :description,
      :image_url,
      :url,
      :site_name,
      :published_time,
      :modified_time,
      :author_name,
      :author_url,
      author_links: [],
      tag_names: []
    ]
  end

  @doc """
  Builds an `og:type=article` card for a published post. Expects
  `post.user`/`post.tags` preloaded (already true at both of this
  app's call sites, via `ExJagaimoBlog.Blogs.preload_post_associations/1`).
  """
  def for_post(conn, %Post{} = post) do
    %Card{
      type: "article",
      title: post.title,
      description: SocialCards.description_for(post),
      image_url:
        non_blank(post.social_image_url) || SocialCards.pick_representative_image_url(post) ||
          fallback_image_url(conn),
      url: permalink_url(conn, post),
      site_name: blog_name(conn),
      published_time: post.publish_at,
      modified_time: post.updated_at,
      author_name: post.user.name,
      author_url: absolute_url(conn, ~p"/authors/#{post.user}"),
      author_links: Enum.map(post.user.links, & &1.url),
      tag_names: Enum.map(post.tags, & &1.name)
    }
  end

  @doc """
  Builds an `og:type=website` card for the landing page or an
  archive/index page.
  """
  def for_website(conn, title) do
    %Card{
      type: "website",
      title: title,
      description: website_description(conn.assigns[:blog]),
      image_url: fallback_image_url(conn),
      url: absolute_url(conn, list_path(conn)),
      site_name: blog_name(conn)
    }
  end

  @doc "Builds an `og:type=website` card for a standalone page such as \"About\"."
  def for_page(conn, %Page{} = page) do
    %Card{
      type: "website",
      title: page.title,
      description: SocialCards.summarize_text(page.body),
      image_url: fallback_image_url(conn),
      url: absolute_url(conn, ~p"/pages/#{page}"),
      site_name: blog_name(conn)
    }
  end

  @doc "Builds an `og:type=profile` card for an author's page."
  def for_author(conn, %User{} = user) do
    %Card{
      type: "profile",
      title: user.name,
      description: SocialCards.summarize_text(user.bio),
      image_url: author_bio_image_url(conn, user) || fallback_image_url(conn),
      url: absolute_url(conn, ~p"/authors/#{user}"),
      author_links: Enum.map(user.links, & &1.url),
      site_name: blog_name(conn)
    }
  end

  # "/posts" shows the same list as "/archive".
  defp list_path(%{request_path: "/posts"} = conn),
    do: list_path(%{conn | request_path: "/archive"})

  defp list_path(%{query_params: %{"page" => page}} = conn) do
    case BlogHelper.parse_page_number(page) do
      1 -> conn.request_path
      number -> "#{conn.request_path}?page=#{number}"
    end
  end

  defp list_path(conn), do: conn.request_path

  defp blog_name(conn) do
    case conn.assigns[:blog] do
      %Blog{name: name} -> name
      _no_blog -> nil
    end
  end

  defp website_description(%Blog{} = blog) do
    about_page = Pages.get_about_page(blog)
    (about_page && SocialCards.summarize_text(about_page.body)) || non_blank(blog.subheading)
  end

  defp website_description(_no_blog), do: nil

  defp non_blank(nil), do: nil
  defp non_blank(""), do: nil
  defp non_blank(text), do: text

  defp author_bio_image_url(conn, %User{id: user_id}) do
    with %Blog{} = blog <- conn.assigns[:blog],
         {:ok, gallery} <- Galleries.get_or_create_author_bio_gallery(blog.id, user_id),
         [image | _] <- Images.active_images_for_gallery(gallery.id) do
      Images.public_url(image, blog)
    else
      _ -> nil
    end
  end

  # The blog's first active hero image, else its active favicon --
  # deterministic (not `CommonViewHelpers.random_active_hero_image/1`'s
  # random pick), since a card a crawler caches shouldn't change image
  # on every fetch.
  defp fallback_image_url(conn) do
    with %Blog{} = blog <- conn.assigns[:blog],
         %Images.Image{} = image <- hero_or_favicon_image(blog) do
      Images.public_url(image, blog)
    else
      _ -> nil
    end
  end

  defp hero_or_favicon_image(blog) do
    case Images.active_images_for(blog.id, "hero") do
      [image | _] -> image
      [] -> List.first(Images.active_images_for(blog.id, "favicon"))
    end
  end
end
