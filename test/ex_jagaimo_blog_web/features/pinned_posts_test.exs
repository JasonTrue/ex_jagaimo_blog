defmodule ExJagaimoBlogWeb.Features.PinnedPostsTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  setup %{conn: conn} do
    blog = insert(:blog, host: "post-embed-test.example.com")
    [_, post | _] = for title <- ~w(One Two Three), do: insert(:post, blog: blog, title: title)

    post
    |> Ecto.Changeset.change(social_image_url: "http://localhost:1/missing.jpg")
    |> ExJagaimoBlog.Repo.update!()

    :ok = ExJagaimoBlog.Blogs.pin_post(post)
    %{conn: visit(conn, "http://#{blog.host}.localtest.me:4002/")}
  end

  @tag browser_context_opts: [viewport: %{width: 360, height: 600}]
  test "on a phone, they're between the latest post and the others", %{conn: conn} do
    conn
    |> measure("latest.bottom <= pinned.top && pinned.bottom <= more.top")
    |> assert_has("body[data-placed=true]")
  end

  @tag browser_context_opts: [viewport: %{width: 1200, height: 800}]
  test "on a wide screen, they're to the right of both", %{conn: conn} do
    conn
    |> measure("""
      latest.right <= pinned.left && more.right <= pinned.left &&
        Math.abs(latest.top - pinned.top) < 1 && more.top - latest.bottom < 60
    """)
    |> assert_has("body[data-placed=true]")
  end

  @tag browser_context_opts: [viewport: %{width: 1200, height: 800}]
  test "an image that doesn't load is left out", %{conn: conn} do
    conn
    |> assert_has("aside li a", text: "Two")
    |> refute_has("aside li img:visible")
  end

  defp measure(conn, condition) do
    evaluate(conn, """
      (() => {
        const box = selector => document.querySelector(selector).getBoundingClientRect()
        const latest = box("main > article")
        const pinned = box("[data-pinned-posts]")
        const more = box("main section")
        document.body.dataset.placed = #{condition}
      })()
    """)
  end
end
