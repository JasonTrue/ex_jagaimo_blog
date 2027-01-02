defmodule ExJagaimoBlog.Search do
  @moduledoc """
  Search features, backed by Meilisearch (open-source edition).

  Configure the connection via `config :ex_jagaimo_blog, ExJagaimoBlog.Search,
  url: ..., api_key: ...` (see config/runtime.exs). `ExJagaimoBlog.Search.create_post_index()`
  creates the backing index and its settings; run `ExJagaimoBlog.Search.reindex_posts()`
  to build the initial index afterwards.
  """

  alias ExJagaimoBlog.Blogs.Post

  @index "posts"

  @doc """
  Creates the backing index for blog post search, and configures which
  fields are searchable, filterable, and sortable.
  """
  def create_post_index do
    with {:ok, _index} <- request(:post, "/indexes", %{uid: @index, primaryKey: "id"}) do
      request(:patch, "/indexes/#{@index}/settings", %{
        searchableAttributes: ["title", "story_text", "tags", "author"],
        filterableAttributes: ["blog.id", "publish_at"],
        sortableAttributes: ["publish_at"]
      })
    end
  end

  @doc """
  Returns `true` if the backing post index already exists.
  """
  def post_index_exists? do
    case request(:get, "/indexes/#{@index}", nil) do
      {:ok, _} -> true
      {:error, {404, _}} -> false
    end
  end

  @doc """
  Reindexes all published blog posts, 1000 items at a time.

  Returns `{:ok, [...]}` with one entry per chunk if successfully submitted
  to Meilisearch for indexing (indexing itself happens asynchronously on the
  Meilisearch side).

  Only tested with relatively small amounts of data so far.
  """
  def reindex_posts do
    ExJagaimoBlog.Repo.transaction(fn ->
      ExJagaimoBlog.Blogs.query_posts()
      |> ExJagaimoBlog.Blogs.only_published()
      |> ExJagaimoBlog.Repo.stream()
      |> Stream.chunk_every(1_000)
      |> Stream.map(fn chunk ->
        documents =
          chunk
          |> ExJagaimoBlog.Repo.preload([:blog, :tags, :user])
          |> Enum.map(&Post.to_search_doc!/1)

        request(:post, "/indexes/#{@index}/documents", documents)
      end)
      |> Enum.to_list()
    end)
  end

  @doc """
  Naive search that checks the title/story_text/tags/author fields for a
  particular blog, restricted to posts already published.

  May offer a mechanism for querying specific fields later but keeping it
  simple for now.
  """
  def search(blog_id, query, opts \\ [])

  def search(blog_id, query, _opts) do
    now = DateTime.utc_now() |> DateTime.to_unix()

    request(:post, "/indexes/#{@index}/search", %{
      q: query,
      filter: "blog.id = #{blog_id} AND publish_at <= #{now}"
    })
  end

  @doc """
  Adds or updates a single post in the search index. `post` must have
  `:blog`, `:tags`, and `:user` preloaded.
  """
  def index_post(%Post{} = post) do
    request(:post, "/indexes/#{@index}/documents", [Post.to_search_doc!(post)])
  end

  @doc """
  Removes a single post from the search index.
  """
  def delete_post(post_id) do
    request(:delete, "/indexes/#{@index}/documents/#{post_id}", nil)
  end

  @doc """
  Same as `index_post/1`, but fire-and-forget: runs in an unlinked task so a
  slow or unreachable Meilisearch instance never blocks or fails a post
  create/update. No-ops when search indexing is disabled (see `config/test.exs`).
  """
  def index_post_async(%Post{} = post) do
    if enabled?(), do: Task.start(fn -> index_post(post) end)
    :ok
  end

  @doc """
  Same as `delete_post/1`, but fire-and-forget. See `index_post_async/1`.
  """
  def delete_post_async(post_id) do
    if enabled?(), do: Task.start(fn -> delete_post(post_id) end)
    :ok
  end

  defp enabled? do
    Application.get_env(:ex_jagaimo_blog, __MODULE__, []) |> Keyword.get(:enabled, true)
  end

  defp request(method, path, body) do
    config = Application.get_env(:ex_jagaimo_blog, __MODULE__, [])
    url = Keyword.fetch!(config, :url) <> path

    auth_headers =
      case Keyword.get(config, :api_key) do
        nil -> []
        api_key -> [{"authorization", "Bearer #{api_key}"}]
      end

    {headers, encoded_body} =
      case body do
        nil -> {auth_headers, ""}
        body -> {[{"content-type", "application/json"} | auth_headers], Jason.encode!(body)}
      end

    method
    |> Finch.build(url, headers, encoded_body)
    |> Finch.request(ExJagaimoBlog.Search.Finch)
    |> handle_response()
  end

  defp handle_response({:ok, %Finch.Response{status: status, body: body}})
       when status in 200..299 do
    Jason.decode(body)
  end

  defp handle_response({:ok, %Finch.Response{status: status, body: body}}) do
    {:error, {status, body}}
  end

  defp handle_response({:error, reason}), do: {:error, reason}
end
