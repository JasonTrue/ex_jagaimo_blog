defmodule ExJagaimoBlogWeb.Features.ShareTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  @moduletag browser_context_opts: [viewport: %{width: 320, height: 640}]

  # Plain http here, so this also covers browsers that refuse the clipboard API.
  test "Share opens a dialog, and Other copies the link", %{conn: conn} do
    blog = insert(:blog, host: "post-embed-test.example.com")
    insert(:post, blog: blog, slug: "soup", publish_at: ~U[2010-04-27 10:00:00Z])

    conn
    |> visit("http://#{blog.host}.localtest.me:4002/archive/2010/4/27/soup")
    |> refute_has("[id^=share-dialog-]:popover-open")
    |> evaluate("""
      document.addEventListener("copy", () => {
        document.body.dataset.copied = document.activeElement.value
      })
    """)
    |> click("button", "Share")
    |> assert_has("[id^=share-dialog-][popover] a", text: "Bluesky")
    |> click("[id^=share-dialog-][popover] button", "Other")
    |> assert_has("[id^=share-dialog-][popover] button", text: "Copied to clipboard")
    |> assert_has("body[data-copied$='/archive/2010/4/27/soup']")
    |> click("[id^=share-dialog-][popover] button[aria-label=Close]")
    |> refute_has("[id^=share-dialog-]:popover-open")
    |> click("button", "Share")
    |> assert_has("[id^=share-dialog-][popover] button", text: "Other")
  end

  test "in the archive, each post's button opens and copies its own", %{conn: conn} do
    blog = insert(:blog, host: "post-embed-test.example.com")

    [_newest, older] =
      for {slug, day} <- [{"newest", 2}, {"older", 1}] do
        insert(:post,
          blog: blog,
          slug: slug,
          publish_at: DateTime.new!(Date.new!(2010, 5, day), ~T[10:00:00])
        )
      end

    conn
    |> visit("http://#{blog.host}.localtest.me:4002/archive")
    |> evaluate("""
      document.addEventListener("copy", () => {
        document.body.dataset.copied = document.activeElement.value
      })
    """)
    |> click("button[popovertarget=share-dialog-#{older.id}]:not([popovertargetaction])")
    |> click("#share-dialog-#{older.id} button", "Other")
    |> assert_has("body[data-copied$='/archive/2010/5/1/older']")
  end
end
