defmodule ExJagaimoBlogWeb.LegacyRedirectController do
  use ExJagaimoBlogWeb, :controller

  @doc """
  Permanently redirects old ".aspx" URLs (left over from the blog's
  previous ASP.NET platform) to the same path with the extension
  removed. This is a catch-all route, so anything else falls through to
  a normal 404.
  """
  def aspx(conn, %{"path" => path_segments}) do
    joined_path = "/" <> Enum.join(path_segments, "/")

    case Regex.run(~r/^(.*)\.aspx$/i, joined_path) do
      [_full, path_without_extension] ->
        conn
        |> put_status(:moved_permanently)
        |> redirect(to: encode_path(path_without_extension) <> query_suffix(conn.query_string))

      nil ->
        conn
        |> put_status(:not_found)
        |> put_view(html: ExJagaimoBlogWeb.ErrorHTML)
        |> render(:"404")
    end
  end

  defp encode_path(path) do
    path
    |> String.split("/")
    |> Enum.map_join("/", fn segment -> URI.encode(segment, &URI.char_unreserved?/1) end)
  end

  defp query_suffix(""), do: ""
  defp query_suffix(query_string), do: "?" <> query_string
end
