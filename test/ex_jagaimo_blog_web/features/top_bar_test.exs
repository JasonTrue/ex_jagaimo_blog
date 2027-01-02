defmodule ExJagaimoBlogWeb.Features.TopBarTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  @moduletag browser_context_opts: [viewport: %{width: 320, height: 600}]

  # An author sees the most.
  setup %{conn: conn} do
    user = insert(:user, name: "Potato Fan With A Long Name")
    blog = insert(:blog, name: "Potato Blog", host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)
    host = "#{blog.host}.localtest.me"
    token = ExJagaimoBlog.Accounts.generate_user_session_token(user)

    conn =
      conn
      |> PhoenixTest.Playwright.add_session_cookie(
        [value: %{user_token: token}, domain: host, path: "/"],
        ExJagaimoBlogWeb.Endpoint.session_options()
      )
      |> visit("http://#{host}:4002/posts/drafts")

    %{conn: conn}
  end

  defp assert_fits(conn) do
    conn
    |> evaluate("""
      document.body.dataset.fits = document.documentElement.scrollWidth <= window.innerWidth &&
        [...document.querySelectorAll("nav, nav :popover-open")].every(element => {
          const {left, right} = element.getBoundingClientRect()
          return left >= 0 && right <= window.innerWidth
        })
    """)
    |> assert_has("body[data-fits=true]")
  end

  test "fits on a narrow phone, with each menu open", %{conn: conn} do
    conn
    |> assert_fits()
    |> click("nav button[aria-label=Menu]")
    |> assert_has("#site-menu a", text: "Archive")
    |> assert_fits()
    |> click("nav button", "Write")
    |> assert_has("#author-menu a", text: "New post")
    |> refute_has("#site-menu:popover-open")
    |> assert_fits()
  end

  test "search opens ready to type in", %{conn: conn} do
    conn
    |> refute_has("#site-search:popover-open")
    |> click("nav button", "Search")
    |> assert_has("#site-search input[name=q]:focus")
    |> assert_fits()
    |> press("#site-search input[name=q]", "Escape")
    |> refute_has("#site-search:popover-open")
  end
end
