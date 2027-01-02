defmodule ExJagaimoBlogWeb.Features.ShareTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  @moduletag browser_context_opts: [viewport: %{width: 320, height: 640}]

  # Plain http here, so this also covers browsers that refuse the clipboard API.
  test "Share opens a dialog, and Other copies the link", %{conn: conn} do
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:post, blog: blog, slug: "soup", publish_at: ~U[2010-04-27 10:00:00Z])

    conn
    |> visit("http://#{blog.host}.localtest.me:4002/archive/2010/4/27/soup")
    |> refute_has("#share-dialog:popover-open")
    |> evaluate("""
      document.addEventListener("copy", () => {
        document.body.dataset.copied = document.activeElement.value
      })
    """)
    |> click("button", "Share")
    |> assert_has("#share-dialog a", text: "Bluesky")
    |> click("#share-dialog button", "Other")
    |> assert_has("#share-dialog button", text: "Copied to clipboard")
    |> assert_has("body[data-copied$='/archive/2010/4/27/soup']")
    |> click("#share-dialog button[aria-label=Close]")
    |> refute_has("#share-dialog:popover-open")
    |> click("button", "Share")
    |> assert_has("#share-dialog button", text: "Other")
  end
end
