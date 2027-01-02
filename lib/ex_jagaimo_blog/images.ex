defmodule ExJagaimoBlog.Images do
  @moduledoc """
  The Images context: uploaded images for blogs, posts, galleries, and
  author bios. See `ExJagaimoBlog.Images.Image`.
  """

  import Ecto.Query

  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.Blogs.PostHistory
  alias ExJagaimoBlog.Galleries
  alias ExJagaimoBlog.Galleries.Gallery
  alias ExJagaimoBlog.Pages.Page
  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.Images.DeleteImageWorker
  alias ExJagaimoBlog.Images.FaviconVariantsWorker
  alias ExJagaimoBlog.Images.Image
  alias ExJagaimoBlog.Images.PostImageSizesWorker
  alias ExJagaimoBlog.Images.Sts

  @favicon_variant_sizes [32, 180, 192, 512]

  @doc """
  The S3 key an image should be stored at:
  `uploads/${user_id}/${blog_id}/${type}/${uuid}` (no leading slash, the normal
  S3 key convention). Always the image's own uuid: a post can have many images,
  so a key built from the post's slug would make them overwrite each other.
  """
  def path_for(user_id, blog_id, type, uuid) do
    "uploads/#{user_id}/#{blog_id}/#{type}/#{uuid}"
  end

  def create_image(attrs) do
    attrs = maybe_resolve_default_gallery(attrs)

    with {:ok, image} <- %Image{} |> Image.changeset(attrs) |> Repo.insert() do
      maybe_auto_activate(image)
    end
  end

  # favicon/hero/author_bio images belong to a default gallery -- resolve
  # (or create) it here so every caller gets a correctly-scoped gallery_id
  # for free, whether or not it already knows about Galleries. A caller
  # that already resolved its own gallery (ImageUploadLive, which caches
  # it in socket assigns across an upload session) can pass gallery_id
  # explicitly to skip the extra lookup.
  defp maybe_resolve_default_gallery(%{gallery_id: _} = attrs), do: attrs

  defp maybe_resolve_default_gallery(attrs) do
    # Any failure to resolve a gallery (including a nonexistent blog_id)
    # is left for the Image changeset's own validation to report -- it
    # already has a foreign_key_constraint(:blog_id) that produces a
    # clearer error than a Gallery-shaped one would.
    case default_gallery_for(attrs) do
      {:ok, gallery} -> Map.put(attrs, :gallery_id, gallery.id)
      _skip_or_error -> attrs
    end
  end

  defp default_gallery_for(%{type: "favicon", blog_id: blog_id}) do
    Galleries.get_or_create_favicon_gallery(blog_id)
  end

  defp default_gallery_for(%{type: "hero", blog_id: blog_id}) do
    Galleries.get_or_create_hero_gallery(blog_id)
  end

  defp default_gallery_for(%{type: "author_bio", blog_id: blog_id, user_id: user_id}) do
    Galleries.get_or_create_author_bio_gallery(blog_id, user_id)
  end

  defp default_gallery_for(_attrs), do: :skip

  def update_image(%Image{} = image, attrs) do
    image
    |> Image.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Activates `image`. When its gallery has `single_active: true` (e.g. the
  default favicon gallery) this also deactivates every other image in
  that same gallery, inside a transaction. Every other gallery (e.g. hero)
  allows 0..n active images, so activating one has no effect on its
  siblings -- as does an image with no gallery at all (`post_embed`, or
  the legacy literal `"gallery"` type).
  """
  def activate_image(%Image{gallery_id: gallery_id} = image) when not is_nil(gallery_id) do
    if Repo.get!(Gallery, gallery_id).single_active do
      Repo.transaction(fn ->
        Image
        |> where([i], i.gallery_id == ^gallery_id and i.id != ^image.id)
        |> Repo.update_all(set: [active: false])

        image
        |> Image.changeset(%{active: true})
        |> Repo.update!()
      end)
    else
      image
      |> Image.changeset(%{active: true})
      |> Repo.update()
    end
  end

  def activate_image(%Image{} = image) do
    image
    |> Image.changeset(%{active: true})
    |> Repo.update()
  end

  @doc "Deactivates `image`. Allowed for any type, including favicon."
  def deactivate_image(%Image{} = image) do
    image
    |> Image.changeset(%{active: false})
    |> Repo.update()
  end

  defp maybe_auto_activate(%Image{active: true} = image), do: {:ok, image}

  defp maybe_auto_activate(%Image{} = image) do
    case active_images_for(image.blog_id, image.type) do
      [] -> activate_image(image)
      [_ | _] -> {:ok, image}
    end
  end

  @doc """
  Deletes every resized copy (if any), then `image`'s
  own underlying S3 object, then its DB row. The S3 deletes happen first
  -- if any fails, the rest (including the DB row) are left untouched
  (so the delete is safely retriable, and never leaves an orphaned S3
  object pointing at nothing).

  `request_fn` defaults to the current process's `:aws_request_fn`
  dictionary entry, then `config :ex_jagaimo_blog, :aws_request_fn`
  (itself defaulting to `ExAws.request/2`) rather than a literal default,
  so callers that can't pass it explicitly -- namely `ImageUploadLive`'s
  delete-confirmation click handler, and `DeleteImageWorker`/
  `FaviconVariantsWorker`'s `perform/1` -- stay overridable in tests
  without making a real AWS call. The process-dictionary entry exists
  specifically so `async: true` Oban worker tests (which run `perform/1`
  synchronously in their own test process, per `Oban.Testing.perform_job/2`)
  can scope their fake per-test via `Process.put/2` instead of racing each
  other over the single global `Application.env` key -- see
  `FaviconVariantsWorker`'s identically-patterned `default_request_fn/0`.
  """
  def delete_image(%Image{} = image, request_fn \\ default_request_fn()) do
    blog = Repo.get!(Blog, image.blog_id)

    with :ok <- delete_variant_objects(blog, image, request_fn),
         {:ok, _result} <- Sts.delete_object(blog, image.s3_key, request_fn) do
      Repo.delete(image)
    end
  end

  defp delete_variant_objects(blog, %Image{variants: variants}, request_fn) do
    Enum.reduce_while(Map.values(variants), :ok, fn key, :ok ->
      case Sts.delete_object(blog, key, request_fn) do
        {:ok, _result} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  @doc false
  def default_request_fn do
    Process.get(:aws_request_fn) ||
      Application.get_env(:ex_jagaimo_blog, :aws_request_fn, &ExAws.request/2)
  end

  @doc """
  Enqueues background deletion (see `ExJagaimoBlog.Images.DeleteImageWorker`)
  of every `post_embed` image scoped by `opts` (`post_id: id`) whose
  `public_url/2` is no longer referenced anywhere in `story_html`, or in any
  earlier version of the post.

  Meant to be called once a post is actually saved (`PostController`'s
  `create/2`/`update/2`), not on every live edit in the browser -- an
  in-progress, unsaved edit that removes an image should never delete the
  S3 object still backing the post's current, published story.
  """
  def enqueue_removed_post_embeds(%Blog{} = blog, story_html, opts) do
    enqueue_unused_post_embeds(blog, [story_html | PostHistory.stories(opts[:post_id])], opts)
  end

  @doc """
  Like `enqueue_removed_post_embeds/3`, but only the given stories count as
  using an image, along with other posts, pages and social cards.
  """
  def enqueue_unused_post_embeds(%Blog{} = blog, stories, opts) do
    case referenced_urls(stories) do
      :unknown ->
        :ok

      referenced ->
        blog.id
        |> list_images_for(Keyword.put(opts, :type, "post_embed"))
        |> Enum.reject(&(public_url(&1, blog) in referenced))
        |> Enum.reject(&used_elsewhere?(public_url(&1, blog), opts[:post_id]))
        |> Enum.each(&enqueue_delete/1)
    end
  end

  # A story that fails to parse is treated as "can't tell what's still
  # referenced" rather than "nothing is referenced" -- the latter would
  # delete every embedded image's S3 object on a parse failure, which is
  # far worse than just skipping cleanup for that save.
  defp referenced_urls(stories) do
    Enum.reduce_while(stories, MapSet.new(), fn story_html, urls ->
      case Floki.parse_fragment(story_html) do
        {:ok, doc} ->
          {:cont, doc |> Floki.attribute("img", "src") |> MapSet.new() |> MapSet.union(urls)}

        {:error, _reason} ->
          {:halt, :unknown}
      end
    end)
  end

  defp used_elsewhere?(url, post_id) do
    Repo.exists?(
      from p in Post,
        where:
          (p.id != ^post_id and fragment("strpos(?, ?) > 0", p.story, ^url)) or
            p.social_image_url == ^url
    ) or Repo.exists?(from p in Page, where: fragment("strpos(?, ?) > 0", p.body, ^url))
  end

  defp enqueue_delete(%Image{id: id}) do
    %{image_id: id} |> DeleteImageWorker.new() |> Oban.insert()
  end

  @doc """
  Lists images for a blog, optionally filtered by `:type` and/or
  `:post_id`, most recently uploaded first.
  """
  def list_images_for(blog_id, opts \\ []) do
    Image
    |> where([i], i.blog_id == ^blog_id)
    |> maybe_filter(:type, opts[:type])
    |> maybe_filter(:post_id, opts[:post_id])
    |> order_by([i], desc: i.inserted_at)
    |> Repo.all()
  end

  @doc """
  The most recently uploaded image for a blog/type, or `nil` if there
  isn't one yet.
  """
  def latest_image_for(blog_id, type) do
    blog_id |> list_images_for(type: type) |> List.first()
  end

  @doc """
  The currently active images for a blog/type -- 0 or 1 for `favicon`,
  0..n for every other type.
  """
  def active_images_for(blog_id, type) do
    Image
    |> where([i], i.blog_id == ^blog_id and i.type == ^type and i.active)
    |> order_by([i], desc: i.inserted_at)
    |> Repo.all()
  end

  @doc """
  Lists every image in a gallery, most recently uploaded first. Unlike
  `list_images_for/2` (which only scopes to blog+type), this is the
  correct way to list a default gallery's images when the gallery might
  be author-scoped (e.g. `author_bio`) -- it never mixes in another
  author's images for the same blog.
  """
  def list_images_for_gallery(gallery_id) do
    Image
    |> where([i], i.gallery_id == ^gallery_id)
    |> order_by([i], desc: i.inserted_at)
    |> Repo.all()
  end

  @doc "The currently active images in a gallery."
  def active_images_for_gallery(gallery_id) do
    Image
    |> where([i], i.gallery_id == ^gallery_id and i.active)
    |> order_by([i], desc: i.inserted_at)
    |> Repo.all()
  end

  @doc """
  The public url an uploaded image is reachable at: `blog`'s
  `image_cdn_url_pattern` with `{key}` substituted for the image's
  `s3_key` when the pattern has a `{key}` placeholder, that same pattern
  used as a bare CDN hostname (`<scheme>://<pattern>/<key>`) when it
  doesn't, or a plain virtual-hosted-style S3 url when no pattern is
  configured at all.
  """
  def public_url(%Image{s3_key: key}, blog), do: url_for_key(key, blog)

  @doc """
  Favicon variant sizes (edge length in pixels) generated by
  `ExJagaimoBlog.Images.FaviconVariantsWorker`: 32 (browser tabs/
  bookmarks), 180 (`apple-touch-icon`), 192 and 512 (the web app
  manifest, for Android/Chrome home-screen icons).
  """
  def favicon_variant_sizes, do: @favicon_variant_sizes

  @doc """
  The S3 key for `image`'s resized favicon variant at `size` (edge
  length in pixels) -- always a PNG, regardless of the original upload's
  format, since that's what every consumer (browser tab icon, manifest,
  apple-touch-icon) expects.
  """
  def variant_key(%Image{s3_key: key}, size) when is_integer(size) do
    "#{key}-#{size}.png"
  end

  @doc """
  The public url for `image`'s resized favicon variant at `size`, or
  `nil` if that variant hasn't been generated yet -- including for every
  non-favicon image, which never has any `variants` at all.
  """
  def variant_url(%Image{variants: variants}, blog, size) when is_integer(size) do
    case Map.get(variants, to_string(size)) do
      nil -> nil
      key -> url_for_key(key, blog)
    end
  end

  @doc """
  The `srcset` of each image that has smaller copies, by the image's own url.
  A browser picks the copy that suits the reader's screen.
  """
  def srcsets(images, blog) do
    for %Image{variants: variants} = image <- images, variants != %{}, into: %{} do
      srcset =
        variants
        |> Enum.sort_by(fn {width, _key} -> String.to_integer(width) end)
        |> Enum.map_join(", ", fn {width, key} -> "#{url_for_key(key, blog)} #{width}w" end)

      {public_url(image, blog), srcset}
    end
  end

  @doc "Persists the keys of `image`'s resized copies, by size."
  def put_variants(%Image{} = image, variants) when is_map(variants) do
    image
    |> Image.changeset(%{variants: variants})
    |> Repo.update()
  end

  @doc """
  Has smaller copies of a favicon, or of an image in a post, made in the
  background. Other images only have their original.
  """
  def enqueue_variants(%Image{type: "favicon", id: id}),
    do: %{image_id: id} |> FaviconVariantsWorker.new() |> Oban.insert()

  def enqueue_variants(%Image{type: "post_embed", id: id}),
    do: %{image_id: id} |> PostImageSizesWorker.new() |> Oban.insert()

  def enqueue_variants(%Image{}), do: :ok

  defp url_for_key(key, %{image_cdn_url_pattern: pattern} = blog) when is_binary(pattern) do
    case String.trim(pattern) do
      "" ->
        s3_url(key, blog)

      trimmed ->
        if String.contains?(trimmed, "{key}") do
          String.replace(trimmed, "{key}", key)
        else
          cdn_host_url(trimmed, key)
        end
    end
  end

  defp url_for_key(key, blog), do: s3_url(key, blog)

  defp s3_url(key, %{s3_bucket_name: bucket, s3_region: region}) do
    "https://#{bucket}.s3.#{region}.amazonaws.com/#{key}"
  end

  # The common case for `image_cdn_url_pattern`: a bare hostname (e.g. a
  # CloudFront alias) with no {key} placeholder at all -- still a real CDN
  # host to use, not a misconfiguration.
  defp cdn_host_url(host, key) do
    host =
      if String.starts_with?(host, "http://") or String.starts_with?(host, "https://") do
        host
      else
        "https://#{host}"
      end

    String.trim_trailing(host, "/") <> "/" <> key
  end

  defp maybe_filter(query, _field, nil), do: query
  defp maybe_filter(query, field, value), do: where(query, [i], field(i, ^field) == ^value)
end
