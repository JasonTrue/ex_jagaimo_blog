defmodule ExJagaimoBlogWeb.CommonViewHelpers do
  @moduledoc """
    Common view functions
  """
  alias ExJagaimoBlog.Blogs

  @doc """
  Whether the current session is an admin session, matching the same
  (not real auth, just a placeholder) check used to gate write access
  to blogs and posts.
  """
  def admin?(conn), do: Plug.Conn.get_session(conn, :current_user) == "admin"

  def permalink_path(_conn, %Blogs.Post{slug: slug, publish_at: publish_at}) do
    "/archive/#{publish_at.year}/#{publish_at.month}/#{publish_at.day}/#{slug}"
  end

  def permalink_url(conn, %Blogs.Post{} = post) do
    absolute_url(conn, permalink_path(conn, post))
  end

  def absolute_url(conn, path) do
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
