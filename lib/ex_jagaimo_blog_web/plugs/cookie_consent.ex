defmodule ExJagaimoBlogWeb.Plugs.CookieConsent do
  @moduledoc """
  Reads the `cookie_consent` cookie (set by `CookieConsentController` when a
  visitor accepts or rejects the cookie banner) and assigns
  `:cookie_consent` -- `nil` (no decision recorded yet), `"accepted"`, or
  `"rejected"` -- so templates and controllers can gate non-essential
  cookies (the Google Analytics snippet in root.html.heex) on it.
  """

  @behaviour Plug

  import Plug.Conn

  @cookie_name "cookie_consent"

  def cookie_name, do: @cookie_name

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    conn = fetch_cookies(conn)
    assign(conn, :cookie_consent, conn.cookies[@cookie_name])
  end
end
