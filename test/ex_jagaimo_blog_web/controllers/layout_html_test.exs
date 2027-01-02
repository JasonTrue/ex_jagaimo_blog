defmodule ExJagaimoBlogWeb.LayoutHTMLTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  # root.html.heex live_renders ReadonlyToastLive, which needs enough real
  # endpoint context (set by the Endpoint's own plug pipeline on a real
  # request) for Phoenix.LiveView.Static.render/3 to work -- a bare
  # build_conn() lacks it.
  defp conn_with_endpoint_context do
    build_conn()
    |> Plug.Conn.put_private(:phoenix_endpoint, ExJagaimoBlogWeb.Endpoint)
    |> Map.put(:secret_key_base, ExJagaimoBlogWeb.Endpoint.config(:secret_key_base))
  end

  defp render_root(assigns) do
    assigns
    |> Map.put_new(:conn, conn_with_endpoint_context())
    |> Map.put_new(:inner_content, "")
    |> Map.put_new(:flash, %{})
    |> ExJagaimoBlogWeb.Layouts.root()
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  test "includes a viewport meta tag so pages render correctly on mobile" do
    html = render_root(%{})

    assert html =~ ~s(<meta name="viewport" content="width=device-width, initial-scale=1.0")
  end

  test "includes an atom feed discovery link using the page title" do
    html = render_root(%{title: "My Page"})

    assert html =~
             ~s(<link rel="alternate" type="application/atom+xml" title="My Page" href="/feed.atom">)
  end

  test "the discovery link falls back to the generic title when none is assigned" do
    html = render_root(%{})

    assert html =~
             ~s(<link rel="alternate" type="application/atom+xml" title="JagaimoBlog" href="/feed.atom">)
  end

  describe "the top bar" do
    defp conn_for(assigns) do
      Enum.reduce(assigns, conn_with_endpoint_context(), fn
        {:user, user}, conn ->
          Plug.Conn.assign(conn, :current_scope, ExJagaimoBlog.Accounts.Scope.for_user(user))

        {key, value}, conn ->
          Plug.Conn.assign(conn, key, value)
      end)
    end

    defp top_bar(assigns),
      do: %{conn: conn_for(assigns)} |> render_root() |> Floki.parse_document!()

    defp menu(document, id) do
      for link <- Floki.find(document, "nav [popover]##{id} a"),
          do: {link |> Floki.text(sep: " ") |> String.split() |> Enum.join(" "), href(link)}
    end

    defp href(link), do: link |> Floki.attribute("href") |> List.first()

    defp buttons(document),
      do: Floki.attribute(document, "nav button[popovertarget]", "popovertarget")

    test "keeps only home, the menu and search in view for readers" do
      document = top_bar([])
      assert buttons(document) == ["site-search", "site-menu"]
      assert Floki.attribute(document, "nav a[aria-label=Home]", "href") == ["/"]
      assert menu(document, "site-menu") == [{"Archive", "/archive"}, {"Log in", "/users/log-in"}]
    end

    test "starts with home, and ends with the menu button" do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      for assigns <- [[], [user: user, blog: blog]] do
        controls = Floki.find(top_bar(assigns), "nav > a, nav > button")
        assert controls |> List.first() |> Floki.attribute("aria-label") == ["Home"]
        assert controls |> List.last() |> Floki.attribute("aria-label") == ["Menu"]
      end
    end

    test "has a search box behind the search button" do
      document = top_bar([])

      assert [_] =
               Floki.find(document, "#site-search[popover] form[action='/search'] input[name=q]")

      assert document |> Floki.find("button[popovertarget=site-search]") |> Floki.text() =~
               "Search"
    end

    test "names its menu button for screen readers" do
      assert Floki.attribute(top_bar([]), "button[popovertarget=site-menu]", "aria-label") ==
               ["Menu"]
    end

    test "has account links in the menu once logged in, without showing the email address" do
      user = insert(:user, name: "Hiromi Example", email: "hiromi@example.com")
      document = top_bar(user: user)

      assert menu(document, "site-menu") == [
               {"Archive", "/archive"},
               {"Hiromi Example Account settings", "/users/settings"},
               {"Log out", "/users/log-out"}
             ]

      refute Floki.raw_html(document) =~ "hiromi@example.com"
    end

    test "gives authors a separate menu for their blog" do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)
      document = top_bar(user: user, blog: blog)

      assert buttons(document) == ["site-search", "author-menu", "site-menu"]

      assert menu(document, "author-menu") == [
               {"New post", "/posts/new"},
               {"My drafts", "/posts/drafts"},
               {"Pages", "/pages"},
               {"Blog settings", "/blogs/#{blog.id}/edit"}
             ]
    end

    test "gives admins who aren't authors only what they can use" do
      blog = insert(:blog)
      document = top_bar(user: insert(:user, is_admin: true), blog: blog)

      assert menu(document, "author-menu") == [
               {"Pages", "/pages"},
               {"Blog settings", "/blogs/#{blog.id}/edit"}
             ]
    end

    test "has no author menu for anyone else" do
      blog = insert(:blog)
      author = insert(:user)
      insert(:authorship, user: author, blog: blog)

      for assigns <- [[blog: blog], [blog: blog, user: insert(:user)], [user: author]] do
        refute "author-menu" in buttons(top_bar(assigns))
      end
    end
  end

  describe "Google Analytics" do
    test "injects the gtag.js snippet when the current blog has a tracking id set and consent was accepted" do
      blog = insert(:blog, google_analytics: "G-ABC123")

      conn =
        conn_with_endpoint_context()
        |> Plug.Conn.assign(:blog, blog)
        |> Plug.Conn.assign(:cookie_consent, "accepted")

      html = render_root(%{conn: conn})

      assert html =~ "https://www.googletagmanager.com/gtag/js?id=G-ABC123"
      assert html =~ ~s[gtag("config", "G-ABC123")]
    end

    test "escapes a tracking id so it can't break out of the inline script" do
      blog = insert(:blog, google_analytics: ~s[")); alert(1); //])

      conn =
        conn_with_endpoint_context()
        |> Plug.Conn.assign(:blog, blog)
        |> Plug.Conn.assign(:cookie_consent, "accepted")

      html = render_root(%{conn: conn})

      # The raw value would close the gtag(...) call and comment out the
      # rest (gtag("config", ")); alert(1); //");) if not escaped -- a
      # correctly-escaped value keeps the closing quote's backslash intact.
      refute html =~ ~s[gtag("config", ")); alert(1); //");]
      assert html =~ ~s[gtag("config", "\\")); alert(1); //");]
    end

    test "omits the snippet when the current blog has no tracking id set" do
      blog = insert(:blog, google_analytics: nil)

      conn =
        conn_with_endpoint_context()
        |> Plug.Conn.assign(:blog, blog)
        |> Plug.Conn.assign(:cookie_consent, "accepted")

      html = render_root(%{conn: conn})

      refute html =~ "googletagmanager.com"
    end

    test "omits the snippet when there's no current blog at all" do
      html = render_root(%{})

      refute html =~ "googletagmanager.com"
    end

    test "omits the snippet when consent hasn't been accepted yet, even with a tracking id set" do
      blog = insert(:blog, google_analytics: "G-ABC123")

      conn =
        conn_with_endpoint_context()
        |> Plug.Conn.assign(:blog, blog)
        |> Plug.Conn.assign(:cookie_consent, nil)

      refute render_root(%{conn: conn}) =~ "googletagmanager.com"
    end

    test "omits the snippet when consent was rejected, even with a tracking id set" do
      blog = insert(:blog, google_analytics: "G-ABC123")

      conn =
        conn_with_endpoint_context()
        |> Plug.Conn.assign(:blog, blog)
        |> Plug.Conn.assign(:cookie_consent, "rejected")

      refute render_root(%{conn: conn}) =~ "googletagmanager.com"
    end
  end

  describe "cookie consent banner" do
    test "shows the banner when the current blog has a tracking id set and no consent decision yet" do
      blog = insert(:blog, google_analytics: "G-ABC123")

      conn =
        conn_with_endpoint_context()
        |> Plug.Conn.assign(:blog, blog)
        |> Plug.Conn.assign(:cookie_consent, nil)

      html = render_root(%{conn: conn})

      assert html =~ ~s(action="/cookie-consent")
    end

    test "shows the banner when cookie_consent_enabled is set, even without a tracking id" do
      blog = insert(:blog, google_analytics: nil, cookie_consent_enabled: true)

      conn =
        conn_with_endpoint_context()
        |> Plug.Conn.assign(:blog, blog)
        |> Plug.Conn.assign(:cookie_consent, nil)

      html = render_root(%{conn: conn})

      assert html =~ ~s(action="/cookie-consent")
    end

    test "omits the banner once a consent decision has been recorded" do
      blog = insert(:blog, google_analytics: "G-ABC123")

      conn =
        conn_with_endpoint_context()
        |> Plug.Conn.assign(:blog, blog)
        |> Plug.Conn.assign(:cookie_consent, "accepted")

      refute render_root(%{conn: conn}) =~ ~s(action="/cookie-consent")
    end

    test "omits the banner when neither a tracking id nor cookie_consent_enabled is set" do
      blog = insert(:blog, google_analytics: nil, cookie_consent_enabled: false)

      conn =
        conn_with_endpoint_context()
        |> Plug.Conn.assign(:blog, blog)
        |> Plug.Conn.assign(:cookie_consent, nil)

      refute render_root(%{conn: conn}) =~ ~s(action="/cookie-consent")
    end

    test "omits the banner when there's no current blog at all" do
      refute render_root(%{}) =~ ~s(action="/cookie-consent")
    end

    test "marks itself so the JS enhancement knows to remove it on decision, instead of updating it in place" do
      blog = insert(:blog, google_analytics: "G-ABC123")

      conn =
        conn_with_endpoint_context()
        |> Plug.Conn.assign(:blog, blog)
        |> Plug.Conn.assign(:cookie_consent, nil)

      html = render_root(%{conn: conn})

      assert html =~ "data-cookie-consent-banner"
    end

    test "carries the blog's Google Analytics id for the JS enhancement to start/stop tracking immediately" do
      blog = insert(:blog, google_analytics: "G-ABC123")

      conn =
        conn_with_endpoint_context()
        |> Plug.Conn.assign(:blog, blog)
        |> Plug.Conn.assign(:cookie_consent, nil)

      html = render_root(%{conn: conn})

      assert html =~ ~s(data-google-analytics="G-ABC123")
    end
  end

  describe "hero image" do
    test "renders nothing when there's no active blog for this request" do
      refute render_root(%{}) =~ "<img"
    end

    test "renders nothing when the active blog has no active hero image" do
      blog = insert(:blog)
      conn = conn_with_endpoint_context() |> Plug.Conn.assign(:blog, blog)

      refute render_root(%{conn: conn}) =~ "<img"
    end

    test "renders the active blog's active hero image" do
      blog = insert(:blog, image_cdn_url_pattern: "https://cdn.example.com/{key}")
      user = insert(:user)

      {:ok, hero} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "hero",
          alt_text: "a lovely hero banner"
        })

      conn = conn_with_endpoint_context() |> Plug.Conn.assign(:blog, blog)
      html = render_root(%{conn: conn})

      assert html =~ "https://cdn.example.com/#{hero.s3_key}"
      assert html =~ "a lovely hero banner"
    end
  end

  describe "favicon" do
    test "renders no favicon link when there's no active blog for this request" do
      refute render_root(%{}) =~ ~s(rel="icon")
    end

    test "renders no favicon link when the active blog has no active favicon" do
      blog = insert(:blog)
      conn = conn_with_endpoint_context() |> Plug.Conn.assign(:blog, blog)

      refute render_root(%{conn: conn}) =~ ~s(rel="icon")
    end

    test "renders a favicon link to the active blog's active favicon image" do
      blog = insert(:blog, image_cdn_url_pattern: "https://cdn.example.com/{key}")
      user = insert(:user)

      {:ok, favicon} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon"
        })

      conn = conn_with_endpoint_context() |> Plug.Conn.assign(:blog, blog)
      html = render_root(%{conn: conn})

      assert html =~ ~s(<link rel="icon" href="https://cdn.example.com/#{favicon.s3_key}">)
    end

    test "uses the 32x32 variant, sized, once it's been generated, instead of the plain link" do
      blog = insert(:blog, image_cdn_url_pattern: "https://cdn.example.com/{key}")
      user = insert(:user)

      {:ok, favicon} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon"
        })

      {:ok, favicon} =
        ExJagaimoBlog.Images.put_variants(favicon, %{
          "32" => ExJagaimoBlog.Images.variant_key(favicon, 32)
        })

      conn = conn_with_endpoint_context() |> Plug.Conn.assign(:blog, blog)
      html = render_root(%{conn: conn})

      variant_url = ExJagaimoBlog.Images.variant_url(favicon, blog, 32)
      assert html =~ ~s(<link rel="icon" sizes="32x32" href="#{variant_url}">)
      refute html =~ ~s(<link rel="icon" href="https://cdn.example.com/#{favicon.s3_key}">)
    end

    test "renders an apple-touch-icon link once the 180 variant has been generated" do
      blog = insert(:blog, image_cdn_url_pattern: "https://cdn.example.com/{key}")
      user = insert(:user)

      {:ok, favicon} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon"
        })

      {:ok, favicon} =
        ExJagaimoBlog.Images.put_variants(favicon, %{
          "180" => ExJagaimoBlog.Images.variant_key(favicon, 180)
        })

      conn = conn_with_endpoint_context() |> Plug.Conn.assign(:blog, blog)
      html = render_root(%{conn: conn})

      variant_url = ExJagaimoBlog.Images.variant_url(favicon, blog, 180)
      assert html =~ ~s(<link rel="apple-touch-icon" sizes="180x180" href="#{variant_url}">)
    end

    test "renders no apple-touch-icon link when the 180 variant hasn't been generated" do
      blog = insert(:blog)
      user = insert(:user)

      {:ok, _favicon} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon"
        })

      conn = conn_with_endpoint_context() |> Plug.Conn.assign(:blog, blog)
      refute render_root(%{conn: conn}) =~ "apple-touch-icon"
    end
  end

  describe "web app manifest" do
    test "always links to the manifest, even with no active blog for this request" do
      assert render_root(%{}) =~ ~s(<link rel="manifest" href="/manifest.webmanifest">)
    end
  end

  describe "flash" do
    test "renders no flash message when none is set" do
      html = render_root(%{})
      refute html =~ "alert-info"
      refute html =~ "alert-error"
    end

    test "renders an info flash message" do
      html = render_root(%{flash: %{"info" => "Blog updated successfully."}})
      assert html =~ "Blog updated successfully."
    end

    test "renders an error flash message" do
      html = render_root(%{flash: %{"error" => "Something went wrong."}})
      assert html =~ "Something went wrong."
    end
  end
end
