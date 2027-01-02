defmodule ExJagaimoBlogWeb.Features.AuthorLinksTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  test "an author adds links and reorders them, and readers see them", %{conn: conn} do
    user = insert(:user, name: "Potato Fan")
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:authorship, user: user, blog: blog)
    post = insert(:post, blog: blog, user: user)
    host = "#{blog.host}.localtest.me"
    token = ExJagaimoBlog.Accounts.generate_user_session_token(user)

    conn
    |> PhoenixTest.Playwright.add_session_cookie(
      [value: %{user_token: token}, domain: host, path: "/"],
      ExJagaimoBlogWeb.Endpoint.session_options()
    )
    |> visit("http://#{host}:4002/users/settings")
    # Clicks made before the links editor has connected are lost.
    |> assert_has(".phx-connected #author-links-form")
    |> click("button", "Add a link")
    |> fill_in("Web address", with: "github.com/potato")
    |> click("button", "Add a link")
    |> fill_in("#user_links_1_url", "Web address", with: "https://potato.example")
    |> fill_in("#user_links_1_label", "Label (optional)", with: "My site")
    |> click("button:not([disabled])", "Move up")
    |> assert_has("#user_links_0_label[value='My site']")
    |> click("button", "Save links")
    |> assert_has("[role=status]", text: "Links saved.")
    |> visit("http://#{host}:4002/posts/#{post.slug}")
    |> assert_has("address a[rel=me][aria-label='My site']")
    |> assert_has("address a[rel=me][aria-label='GitHub']")

    assert ["https://potato.example", "https://github.com/potato"] =
             Enum.map(ExJagaimoBlog.Accounts.get_user!(user.id).links, & &1.url)
  end
end
