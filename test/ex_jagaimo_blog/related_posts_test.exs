defmodule ExJagaimoBlog.RelatedPostsTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.RelatedPosts
  alias ExJagaimoBlog.RelatedPosts.RefreshWorker

  setup do
    blog = insert(:blog)

    # Words are only worth comparing in a blog that's about more than one thing.
    for n <- 1..8, do: post(blog, "Filler #{n}", "<p>word#{<<?a + n>>} thing#{<<?k + n>>}</p>")

    matcha = post(blog, "Matcha ice cream", "<p>Whisk the matcha powder into cream.</p>")
    cookies = post(blog, "Cookies", "<p>Bake with matcha powder and butter.</p>")
    %{blog: blog, matcha: matcha, cookies: cookies}
  end

  defp post(blog, title, story, fields \\ []),
    do: insert(:post, [blog: blog, title: title, story: story] ++ fields)

  defp refresh, do: assert(:ok = perform_job(RefreshWorker, %{}))
  defp related(post), do: post |> RelatedPosts.list() |> Enum.map(& &1.id)

  test "finds posts that share distinctive words, both ways round", ctx do
    assert related(ctx.matcha) == []
    refresh()
    assert related(ctx.matcha) == [ctx.cookies.id]
    assert related(ctx.cookies) == [ctx.matcha.id]
  end

  test "finds posts in Japanese", %{blog: blog} do
    one = post(blog, "益子の旅", "<p>陶芸家に会いました。</p>")
    two = post(blog, "器", "<p>益子で陶芸を習った。</p>")
    refresh()
    assert related(one) == [two.id]
  end

  test "finds posts that share an unusual tag", %{blog: blog} do
    tag = insert(:tag, name: "Korea")
    one = post(blog, "Arrival", "<p>Seoul.</p>", tags: [tag])
    two = post(blog, "Market", "<p>Namdaemun.</p>", tags: [tag])
    refresh()
    assert related(one) == [two.id]
  end

  test "shows nothing for a post like no other, and at most four", %{blog: blog} = ctx do
    lonely = post(blog, "Zebra", "<p>Stripes.</p>")
    for n <- 1..5, do: post(blog, "Matcha #{n}", "<p>matcha powder</p>")
    for n <- 1..12, do: post(blog, "More", "<p>other#{<<?a + n>>}</p>")
    refresh()
    assert related(lonely) == []
    assert length(related(ctx.matcha)) == 4
  end

  test "leaves out drafts and other blogs, even before the next refresh", ctx do
    story = "<p>matcha powder</p>"
    post(ctx.blog, "Draft", story, status: "draft")
    post(insert(:blog), "Elsewhere", story)
    refresh()
    assert related(ctx.matcha) == [ctx.cookies.id]

    {:ok, _} = Blogs.unpublish_post(ctx.cookies)
    assert related(ctx.matcha) == []
  end

  test "a deleted post goes at once, and matches that no longer hold go later", ctx do
    refresh()
    {:ok, _} = Blogs.update_post(ctx.cookies, %{"title" => "Bolts", "story" => "<p>Nuts.</p>"})
    refresh()
    assert related(ctx.matcha) == []

    other = post(ctx.blog, "Matcha latte", "<p>matcha powder</p>")
    refresh()
    assert related(ctx.matcha) == [other.id]
    {:ok, _} = Blogs.delete_post(other)
    assert related(ctx.matcha) == []
  end

  test "copes with posts that have no title or text", %{blog: blog} do
    post(blog, nil, nil)
    refresh()
  end

  test "is refreshed soon after a post is saved, once however many are", ctx do
    {:ok, _} = Blogs.autosave_post(ctx.matcha, %{"title" => "Typing"})
    refute_enqueued(worker: RefreshWorker)

    for post <- [ctx.matcha, ctx.cookies],
        do: {:ok, _} = Blogs.update_post(post, %{"title" => "New"})

    {:ok, _} = Blogs.unpublish_post(ctx.cookies)
    assert [_] = all_enqueued(worker: RefreshWorker)
  end
end
