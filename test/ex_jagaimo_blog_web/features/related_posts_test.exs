defmodule ExJagaimoBlogWeb.Features.RelatedPostsTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  test "a reader can open a post's related posts from the archive", %{conn: conn} do
    blog = insert(:blog, host: "post-embed-test.example.com")

    [one, two, three] =
      for title <- ~w(One Two Three), do: insert(:post, blog: blog, title: title)

    ExJagaimoBlog.Repo.insert_all("related_posts", [
      %{post_id: one.id, related_post_id: three.id, score: 0.5},
      %{post_id: two.id, related_post_id: one.id, score: 0.5}
    ])

    conn
    |> visit("http://#{blog.host}.localtest.me:4002/archive")
    |> click("#related-posts-#{one.id} button", "Related posts...")
    |> assert_has("#related-posts-#{one.id} li a", text: "Three")
    |> refute_has("#related-posts-#{two.id} li")
    |> click("#related-posts-#{one.id} li a", "Three")
    |> assert_has("h1", text: "Three")
  end
end
