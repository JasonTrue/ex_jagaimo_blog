defmodule ExJagaimoBlogWeb.SearchController do
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Blogs.Blog
  import ExJagaimoBlogWeb.Helpers.BlogHelper

  plug :put_blog_assign

  def index(conn, params) do
    query = params |> Map.get("q", "") |> to_string() |> String.trim()

    {hits, error} = search(conn.assigns[:blog], query)

    render(conn, "index.html",
      query: query,
      hits: hits,
      error: error,
      title: gettext("Search")
    )
  end

  defp search(_blog, ""), do: {[], nil}

  defp search(%Blog{id: blog_id}, query) do
    case ExJagaimoBlog.Search.search(blog_id, query) do
      {:ok, %{"hits" => hits}} ->
        {hits, nil}

      {:error, _reason} ->
        {[], gettext("Search is temporarily unavailable. Please try again later.")}
    end
  end

  defp search(nil, _query), do: {[], nil}

  defp put_blog_assign(conn, _opts), do: maybe_set_blog(conn)
end
