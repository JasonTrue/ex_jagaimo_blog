defmodule ExJagaimoBlogWeb.Plugs.LegacyAspxRedirect do
  @moduledoc """
  Permanently redirects old ".aspx" URLs (left over from the blog's
  previous ASP.NET platform) to the same path with the extension
  removed.

  Runs in the endpoint, before the router dispatches to a route, since
  some ".aspx" paths (e.g. "/archive/:year/:month/:day/:id.aspx")
  structurally match a more specific route too -- letting the router
  pick first would bind the literal ".aspx"-suffixed string to that
  route's param instead of ever reaching a catch-all redirect.
  """

  import Plug.Conn

  @aspx_path_regex ~r/^(.*)\.aspx$/i

  def init(opts), do: opts

  def call(conn, _opts) do
    case Regex.run(@aspx_path_regex, conn.request_path) do
      [_full, path_without_extension] ->
        location = encode_path(path_without_extension) <> query_suffix(conn.query_string)

        conn
        |> put_resp_header("location", location)
        |> send_resp(:moved_permanently, "")
        |> halt()

      nil ->
        conn
    end
  end

  defp encode_path(path) do
    # conn.request_path (unlike the router's own path params) is still
    # percent-encoded at this point, so it must be decoded before
    # re-encoding -- otherwise a literal "%" gets re-escaped to "%25",
    # double-encoding anything already escaped (e.g. "%20" -> "%2520").
    path
    |> URI.decode()
    |> String.split("/")
    |> Enum.map_join("/", fn segment -> URI.encode(segment, &URI.char_unreserved?/1) end)
  end

  defp query_suffix(""), do: ""
  defp query_suffix(query_string), do: "?" <> query_string
end
