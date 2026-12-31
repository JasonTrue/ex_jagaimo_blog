defmodule ExJagaimoBlogWeb.LegalHTMLTest do
  use ExJagaimoBlogWeb.ConnCase

  defp visit(conn, blog, path) do
    conn |> Map.put(:host, blog.host) |> get(path)
  end

  describe "GET /privacy-policy" do
    test "cites the company_name as the data controller when set", %{conn: conn} do
      blog = insert(:blog, name: "My Blog", company_name: "Example Press K.K.")

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      assert html =~ "Example Press K.K."
    end

    test "falls back to the blog's name when company_name is blank", %{conn: conn} do
      blog = insert(:blog, name: "My Blog", company_name: nil)

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      assert html =~ "My Blog"
    end

    test "includes the company address when present", %{conn: conn} do
      blog = insert(:blog, company_address: "1-1 Example, Shibuya-ku, Tokyo")

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      assert html =~ "1-1 Example, Shibuya-ku, Tokyo"
    end

    test "omits any address sentence when company_address is blank", %{conn: conn} do
      blog = insert(:blog, company_address: nil)

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      refute html =~ "registered address"
    end

    test "includes a privacy contact email when present", %{conn: conn} do
      blog = insert(:blog, privacy_contact_email: "privacy@example.com")

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      assert html =~ "privacy@example.com"
    end

    test "includes the Google Analytics processor clause when google_analytics is set", %{
      conn: conn
    } do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      assert html =~ "Google"
    end

    test "omits the Google Analytics processor clause when google_analytics is blank", %{
      conn: conn
    } do
      blog = insert(:blog, google_analytics: nil)

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      refute html =~ "Google"
    end

    test "includes a governing-law clause naming the jurisdiction when present", %{conn: conn} do
      blog = insert(:blog, jurisdiction: "Japan")

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      assert html =~ "Japan"
    end

    test "omits the governing-law section when jurisdiction is blank", %{conn: conn} do
      blog = insert(:blog, jurisdiction: nil)

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      refute html =~ "Governing law"
    end

    test "redirects to /blogs when no blog matches the current host", %{conn: conn} do
      conn =
        conn
        |> Map.put(:host, "no-blog-matches-this.example.com")
        |> get(~p"/privacy-policy")

      assert redirected_to(conn) == ~p"/blogs"
    end

    test "offers the cookie-consent form when cookie consent is required", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      assert html =~ ~s(action="/cookie-consent")
    end

    test "shows the current consent status alongside the form", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html =
        conn
        |> Map.put(:host, blog.host)
        |> Plug.Conn.put_req_header("cookie", "cookie_consent=accepted")
        |> get(~p"/privacy-policy")
        |> html_response(200)

      assert html =~ "You have accepted"
      assert html =~ ~s(action="/cookie-consent")
    end

    test "marks the Accept button with a checkmark when consent was accepted", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html =
        conn
        |> Map.put(:host, blog.host)
        |> Plug.Conn.put_req_header("cookie", "cookie_consent=accepted")
        |> get(~p"/privacy-policy")
        |> html_response(200)

      assert html =~ ~r{value="accepted".*?hero-check-circle-solid}s
    end

    test "marks the status text and form so the JS enhancement can update them in place", %{
      conn: conn
    } do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      assert html =~ "data-cookie-consent-section"
      assert html =~ "data-cookie-consent-status"
      assert html =~ ~s(data-google-analytics="G-ABC1234567")
    end

    test "omits the cookie-consent form when cookie consent isn't required", %{conn: conn} do
      blog = insert(:blog, google_analytics: nil, cookie_consent_enabled: false)

      html = visit(conn, blog, ~p"/privacy-policy") |> html_response(200)

      refute html =~ ~s(action="/cookie-consent")
    end
  end

  describe "GET /cookie-policy" do
    test "always describes the necessary session cookie", %{conn: conn} do
      blog = insert(:blog, google_analytics: nil, cookie_consent_enabled: false)

      html = visit(conn, blog, ~p"/cookie-policy") |> html_response(200)

      assert html =~ "session"
    end

    test "links to the Privacy Policy", %{conn: conn} do
      blog = insert(:blog, google_analytics: nil, cookie_consent_enabled: false)

      html = visit(conn, blog, ~p"/cookie-policy") |> html_response(200)

      assert html =~ ~s(href="/privacy-policy")
    end

    test "includes the Google Analytics cookies when google_analytics is set", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html = visit(conn, blog, ~p"/cookie-policy") |> html_response(200)

      assert html =~ "_ga"
    end

    test "omits analytics cookies when google_analytics is blank and consent isn't enabled", %{
      conn: conn
    } do
      blog = insert(:blog, google_analytics: nil, cookie_consent_enabled: false)

      html = visit(conn, blog, ~p"/cookie-policy") |> html_response(200)

      refute html =~ "_ga"
    end

    test "includes the accept/reject form when cookie consent is required", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html = visit(conn, blog, ~p"/cookie-policy") |> html_response(200)

      assert html =~ ~s(action="/cookie-consent")
    end

    test "omits the accept/reject form when cookie consent isn't required", %{conn: conn} do
      blog = insert(:blog, google_analytics: nil, cookie_consent_enabled: false)

      html = visit(conn, blog, ~p"/cookie-policy") |> html_response(200)

      refute html =~ ~s(action="/cookie-consent")
    end

    test "marks the status text and form so the JS enhancement can update them in place", %{
      conn: conn
    } do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html = visit(conn, blog, ~p"/cookie-policy") |> html_response(200)

      assert html =~ "data-cookie-consent-section"
      assert html =~ "data-cookie-consent-status"
    end

    test "carries the blog's Google Analytics id for the JS enhancement to start/stop tracking immediately",
         %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html = visit(conn, blog, ~p"/cookie-policy") |> html_response(200)

      assert html =~ ~s(data-google-analytics="G-ABC1234567")
    end

    test "omits the Google Analytics data attribute when it isn't set", %{conn: conn} do
      blog = insert(:blog, google_analytics: nil, cookie_consent_enabled: true)

      html = visit(conn, blog, ~p"/cookie-policy") |> html_response(200)

      refute html =~ "data-google-analytics"
    end

    test "shows that no choice has been made yet when there's no consent cookie", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html = visit(conn, blog, ~p"/cookie-policy") |> html_response(200)

      assert html =~ "haven&#39;t made a choice"
    end

    test "marks the Accept button with a checkmark when consent was accepted", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html =
        conn
        |> Map.put(:host, blog.host)
        |> Plug.Conn.put_req_header("cookie", "cookie_consent=accepted")
        |> get(~p"/cookie-policy")
        |> html_response(200)

      assert html =~ ~r{value="accepted".*?hero-check-circle-solid}s
    end

    test "marks the Reject button with a checkmark when consent was rejected", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html =
        conn
        |> Map.put(:host, blog.host)
        |> Plug.Conn.put_req_header("cookie", "cookie_consent=rejected")
        |> get(~p"/cookie-policy")
        |> html_response(200)

      assert html =~ ~r{value="rejected".*?hero-check-circle-solid}s
    end

    test "shows no checkmark when no consent decision has been made", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html = visit(conn, blog, ~p"/cookie-policy") |> html_response(200)

      refute html =~ "hero-check-circle-solid"
    end

    test "shows the accepted status when the consent cookie is \"accepted\"", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html =
        conn
        |> Map.put(:host, blog.host)
        |> Plug.Conn.put_req_header("cookie", "cookie_consent=accepted")
        |> get(~p"/cookie-policy")
        |> html_response(200)

      assert html =~ "You have accepted"
    end

    test "shows the rejected status when the consent cookie is \"rejected\"", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html =
        conn
        |> Map.put(:host, blog.host)
        |> Plug.Conn.put_req_header("cookie", "cookie_consent=rejected")
        |> get(~p"/cookie-policy")
        |> html_response(200)

      assert html =~ "You have rejected"
    end

    test "still offers the form to change a previously-recorded decision", %{conn: conn} do
      blog = insert(:blog, google_analytics: "G-ABC1234567")

      html =
        conn
        |> Map.put(:host, blog.host)
        |> Plug.Conn.put_req_header("cookie", "cookie_consent=accepted")
        |> get(~p"/cookie-policy")
        |> html_response(200)

      assert html =~ ~s(action="/cookie-consent")
    end

    test "redirects to /blogs when no blog matches the current host", %{conn: conn} do
      conn =
        conn
        |> Map.put(:host, "no-blog-matches-this.example.com")
        |> get(~p"/cookie-policy")

      assert redirected_to(conn) == ~p"/blogs"
    end
  end
end
