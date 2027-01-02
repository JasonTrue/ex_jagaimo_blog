defmodule ExJagaimoBlog.TimeZonesTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.TimeZones

  test "shifts a time to a zone, including daylight saving" do
    summer = ~U[2007-07-01 03:00:00Z]
    winter = ~U[2007-01-01 03:00:00Z]

    assert %{day: 30, hour: 20} = TimeZones.shift(summer, "America/Los_Angeles")
    assert %{day: 31, hour: 19} = TimeZones.shift(winter, "America/Los_Angeles")
    assert %{day: 1, hour: 12} = TimeZones.shift(summer, "Asia/Tokyo")
  end

  test "a time without a zone stays as it is" do
    assert TimeZones.shift(~U[2007-07-01 03:00:00Z], nil) == ~U[2007-07-01 03:00:00Z]
  end

  test "a blog starts on UTC, and only takes a real zone" do
    assert %Blog{}.time_zone == "Etc/UTC"
    assert Blog.changeset(%Blog{}, %{name: "A", time_zone: "Asia/Tokyo"}).valid?

    for bad <- ["Mars/Olympus", "+09:00", nil] do
      changeset = Blog.changeset(%Blog{}, %{name: "A", time_zone: bad})
      assert %{time_zone: [_]} = errors_on(changeset)
    end
  end

  describe "publishing" do
    setup do
      blog = insert(:blog, time_zone: "Asia/Tokyo")
      {:ok, draft} = Blogs.create_draft_post(blog.id, insert(:user).id)
      %{blog: blog, draft: draft}
    end

    test "keeps the blog's zone on the post, even if the blog's changes later", ctx do
      assert ctx.draft.time_zone == nil

      {:ok, post} = Blogs.update_post(ctx.draft, %{title: "First", story: "<p>Hi</p>"})
      assert post.time_zone == "Asia/Tokyo"

      {:ok, _} = Blogs.update_blog(ctx.blog, %{time_zone: "Europe/Paris"})
      {:ok, post} = Blogs.update_post(post, %{title: "Again", story: "<p>Hi</p>"})
      assert post.time_zone == "Asia/Tokyo"
      assert Repo.reload!(post).time_zone == "Asia/Tokyo"
    end

    test "leaves an earlier post without a zone alone", ctx do
      post = insert(:post, blog: ctx.blog, publish_at: ~U[2007-01-01 20:00:00Z])
      {:ok, post} = Blogs.update_post(post, %{title: "Edited"})
      assert post.time_zone == nil
      assert post.publish_at == ~U[2007-01-01 20:00:00Z]
    end
  end

  test "the archive's dates are the post's own" do
    blog = insert(:blog)

    # Still 31 December in Seattle, and already 1 January in Tokyo.
    seattle =
      insert(:post,
        blog: blog,
        publish_at: ~U[2007-01-01 03:00:00Z],
        time_zone: "America/Los_Angeles"
      )

    tokyo =
      insert(:post, blog: blog, publish_at: ~U[2007-12-31 20:00:00Z], time_zone: "Asia/Tokyo")

    plain = insert(:post, blog: blog, publish_at: ~U[2005-06-01 23:00:00Z])

    ids = fn ymd ->
      Post |> Blogs.maybe_filter_post_by_year_month_day(ymd) |> Repo.all() |> Enum.map(& &1.id)
    end

    assert ids.(%{year: 2006, month: 12, day: 31}) == [seattle.id]
    assert ids.(%{year: 2007}) == []
    assert ids.(%{year: 2008, month: 1, day: 1}) == [tokyo.id]
    assert ids.(%{year: 2005, month: 6, day: 1}) == [plain.id]
    assert Blogs.list_post_years_for_blog(blog) == [2008, 2006, 2005]
  end

  test "search results know their post's zone" do
    post = insert(:post, time_zone: "Asia/Tokyo") |> Repo.preload([:blog, :user, :tags])
    assert Post.to_search_doc!(post).time_zone == "Asia/Tokyo"
  end
end
