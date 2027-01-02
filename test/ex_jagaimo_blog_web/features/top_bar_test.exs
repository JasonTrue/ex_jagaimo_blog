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

  @tag browser_context_opts: [
         viewport: %{width: 320, height: 600},
         has_touch: true,
         is_mobile: true
       ]
  test "is easy to tap on a touch screen", %{conn: conn} do
    conn
    |> assert_tappable("nav > a, nav > button")
    |> assert_fits()
    |> click("nav button[aria-label=Menu]")
    |> assert_tappable("#site-menu a")
    |> assert_below_bar("#site-menu")
    |> click("nav button", "Write")
    |> assert_tappable("#author-menu a")
    |> assert_below_bar("#author-menu")
    |> assert_fits()
    |> click("nav button", "Search")
    |> assert_tappable("#site-search input, #site-search button")
    |> assert_below_bar("#site-search")
  end

  test "the focused search field stays clear of its button", %{conn: conn} do
    conn
    |> click("nav button", "Search")
    |> assert_has("#site-search input[name=q]:focus")
    |> assert_clear_of_button("#site-search")
    |> visit("/search")
    |> click(".max-w-3xl input[name=q]")
    |> assert_clear_of_button(".max-w-3xl")
  end

  defp assert_clear_of_button(conn, container) do
    conn
    |> evaluate("""
      (() => {
        const input = document.querySelector("#{container} input[name=q]")
        const button = document.querySelector("#{container} button[type=submit]")
        const {outlineWidth, outlineOffset} = getComputedStyle(input)
        const edge = input.getBoundingClientRect().right +
          parseFloat(outlineWidth) + parseFloat(outlineOffset)
        document.body.dataset.clear =
          edge <= button.getBoundingClientRect().left && "#{container}"
      })()
    """)
    |> assert_has(~s(body[data-clear="#{container}"]))
  end

  defp assert_tappable(conn, selector) do
    conn
    |> evaluate("""
      document.body.dataset.tappable =
        [...document.querySelectorAll(#{inspect(selector)})].every(element => {
          const {width, height} = element.getBoundingClientRect()
          return width >= 44 && height >= 44
        }) && #{inspect(selector)}
    """)
    |> assert_has(~s(body[data-tappable="#{selector}"]))
  end

  defp assert_below_bar(conn, selector) do
    conn
    |> evaluate("""
      document.body.dataset.below =
        document.querySelector(#{inspect(selector)}).getBoundingClientRect().top >=
          document.querySelector("nav").getBoundingClientRect().bottom && #{inspect(selector)}
    """)
    |> assert_has(~s(body[data-below="#{selector}"]))
  end
end
