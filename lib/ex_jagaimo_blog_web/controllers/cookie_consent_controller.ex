defmodule ExJagaimoBlogWeb.CookieConsentController do
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlogWeb.Plugs.CookieConsent

  @statuses ~w(accepted rejected)
  @max_age 60 * 60 * 24 * 365

  def create(conn, %{"status" => status} = params) when status in @statuses do
    conn =
      put_resp_cookie(conn, CookieConsent.cookie_name(), status,
        max_age: @max_age,
        http_only: true
      )

    if xhr?(conn) do
      send_resp(conn, 204, "")
    else
      redirect(conn, to: safe_return_to(params["return_to"]))
    end
  end

  def create(conn, _params) do
    send_resp(conn, 400, "invalid status")
  end

  # The JS enhancement in assets/js/cookie_consent.js submits via fetch so it
  # can update the page in place instead of navigating -- it doesn't need
  # (or want) the redirect a plain form post relies on for the no-JS
  # fallback.
  defp xhr?(conn) do
    get_req_header(conn, "x-requested-with") == ["XMLHttpRequest"]
  end

  # Only a same-site, root-relative path is safe to redirect to -- this
  # value comes from a client-submitted hidden form field (set to
  # current_path/1 at render time), so a "//evil.example.com" (a
  # protocol-relative URL, still accepted by browsers as an absolute
  # redirect) must be rejected the same as a full "https://...".
  defp safe_return_to(path) when is_binary(path) do
    if String.starts_with?(path, "/") and not String.starts_with?(path, "//") do
      path
    else
      "/"
    end
  end

  defp safe_return_to(_path), do: "/"
end
