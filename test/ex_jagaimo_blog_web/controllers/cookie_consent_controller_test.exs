defmodule ExJagaimoBlogWeb.CookieConsentControllerTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlogWeb.Plugs.CookieConsent

  describe "create" do
    test "accepting sets the cookie and redirects to return_to", %{conn: conn} do
      conn = post(conn, ~p"/cookie-consent", status: "accepted", return_to: "/archive")

      assert redirected_to(conn) == "/archive"
      assert conn.resp_cookies[CookieConsent.cookie_name()].value == "accepted"
    end

    test "rejecting sets the cookie and redirects to return_to", %{conn: conn} do
      conn = post(conn, ~p"/cookie-consent", status: "rejected", return_to: "/archive")

      assert redirected_to(conn) == "/archive"
      assert conn.resp_cookies[CookieConsent.cookie_name()].value == "rejected"
    end

    test "falls back to / when return_to isn't a safe same-site path", %{conn: conn} do
      conn = post(conn, ~p"/cookie-consent", status: "accepted", return_to: "//evil.example.com")

      assert redirected_to(conn) == "/"
    end

    test "falls back to / when return_to is missing", %{conn: conn} do
      conn = post(conn, ~p"/cookie-consent", status: "accepted")

      assert redirected_to(conn) == "/"
    end

    test "rejects an invalid status without setting the cookie", %{conn: conn} do
      conn = post(conn, ~p"/cookie-consent", status: "maybe", return_to: "/archive")

      assert conn.status == 400
      refute Map.has_key?(conn.resp_cookies, CookieConsent.cookie_name())
    end
  end
end
