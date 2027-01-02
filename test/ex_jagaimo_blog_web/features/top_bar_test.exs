defmodule ExJagaimoBlogWeb.Features.TopBarTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  @moduletag browser_context_opts: [viewport: %{width: 320, height: 600}]

  # An author sees the most icons.
  test "fits on a narrow phone for an author", %{conn: conn} do
    user = insert(:user, name: "Potato Fan With A Long Name")
    blog = insert(:blog, name: "Potato Blog", host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)
    host = "#{blog.host}.localtest.me"
    token = ExJagaimoBlog.Accounts.generate_user_session_token(user)

    conn
    |> PhoenixTest.Playwright.add_session_cookie(
      [value: %{user_token: token}, domain: host, path: "/"],
      ExJagaimoBlogWeb.Endpoint.session_options()
    )
    |> visit("http://#{host}:4002/posts/drafts")
    |> assert_has("nav a[aria-label='Log out']")
    |> evaluate("""
      document.body.dataset.fits = document.documentElement.scrollWidth <= window.innerWidth
    """)
    |> assert_has("body[data-fits=true]")
  end
end
