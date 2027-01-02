defmodule ExJagaimoBlogWeb.Features.PagesTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  test "an author writes a page, and it's linked from the footer", %{conn: conn} do
    user = insert(:user, name: "Potato Fan")
    blog = insert(:blog, name: "Potato Blog", host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)
    host = "#{blog.host}.localtest.me"
    token = ExJagaimoBlog.Accounts.generate_user_session_token(user)

    conn
    |> PhoenixTest.Playwright.add_session_cookie(
      [value: %{user_token: token}, domain: host, path: "/"],
      ExJagaimoBlogWeb.Endpoint.session_options()
    )
    |> visit("http://#{host}:4002/")
    |> click("nav button", "Write")
    |> click("#author-menu a", "Pages")
    |> click("a", "New page")
    |> fill_in("Title", with: "About")
    |> type(".ProseMirror", "I like soup.")
    |> check("Published")
    |> click("button", "Save")
    |> assert_has("h1", text: "About")
    |> assert_has("article", text: "I like soup.")
    |> visit("http://#{host}:4002/archive")
    |> click("footer[data-site-pages] a", "About")
    |> assert_has("article", text: "I like soup.")
  end
end
