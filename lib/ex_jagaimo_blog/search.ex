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
  Reindexes all blog posts, 1000 items at a time.

  Returns `{:ok, [...]}` with one entry per chunk if successfully submitted
  to Meilisearch for indexing (indexing itself happens asynchronously on the
  Meilisearch side).

  Only tested with relatively small amounts of data so far.
  """
  def reindex_posts do
    ExJagaimoBlog.Repo.transaction(fn ->
      ExJagaimoBlog.Blogs.query_posts()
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

  defp request(method, path, body) do
    config = Application.get_env(:ex_jagaimo_blog, __MODULE__, [])
    url = Keyword.fetch!(config, :url) <> path

    headers =
      [{"content-type", "application/json"}] ++
        case Keyword.get(config, :api_key) do
          nil -> []
          api_key -> [{"authorization", "Bearer #{api_key}"}]
        end

    method
    |> Finch.build(url, headers, Jason.encode!(body))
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
