defmodule ExJagaimoBlogWeb.Features.ShareTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  test "Share copies the post's address where the browser has no share menu", %{conn: conn} do
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:post, blog: blog, slug: "soup", publish_at: ~U[2010-04-27 10:00:00Z])

    conn
    |> visit("http://#{blog.host}.localtest.me:4002/archive/2010/4/27/soup")
    |> evaluate("""
      Object.defineProperty(navigator, "share", {value: undefined});
      Object.defineProperty(navigator, "clipboard", {
        value: {writeText: async text => { document.body.dataset.copied = text }}
      });
    """)
    |> click("button", "Share")
    |> assert_has("button", text: "Link copied")
    |> assert_has("body[data-copied$='/archive/2010/4/27/soup']")
  end
end
