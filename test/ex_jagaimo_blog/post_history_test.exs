defmodule ExJagaimoBlog.PostHistoryTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.PostHistory
  alias ExJagaimoBlog.Blogs.PostRevision
  alias ExJagaimoBlog.Images

  setup do
    user = insert(:user)
    post = insert(:post, user: user, title: "Soup", story: "<p>one</p>", summary: "Hot")
    %{post: post, user: user}
  end

  defp stories(post), do: post |> PostHistory.list() |> Enum.map(& &1.story)

  defp age(post, minutes) do
    time = DateTime.utc_now() |> DateTime.add(-minutes, :minute) |> DateTime.truncate(:second)

    Repo.update_all(from(r in PostRevision, where: r.post_id == ^post.id),
      set: [inserted_at: time, updated_at: time]
    )
  end

  test "the first change also keeps what was there before", %{post: post, user: user} do
    {:ok, post} = Blogs.update_post(post, %{"story" => "<p>two</p>"}, user)

    assert [new, old] = PostHistory.list(post)
    assert %{story: "<p>two</p>", saved: true, user_id: user_id} = new
    assert user_id == user.id
    assert %{title: "Soup", story: "<p>one</p>", summary: "Hot", user_id: nil} = old
  end

  test "every save is kept, but a save that changes nothing isn't", %{post: post, user: user} do
    for story <- ["<p>two</p>", "<p>three</p>", "<p>three</p>"] do
      {:ok, _} = Blogs.update_post(post, %{"story" => story}, user)
    end

    assert stories(post) == ["<p>three</p>", "<p>two</p>", "<p>one</p>"]
  end

  test "autosaves close together share a version, and later ones don't", %{post: post, user: user} do
    for story <- ["<p>a</p>", "<p>ab</p>"] do
      {:ok, _} = Blogs.autosave_post(post, %{"story" => story}, user)
    end

    assert stories(post) == ["<p>ab</p>", "<p>one</p>"]

    age(post, 6)
    {:ok, _} = Blogs.autosave_post(post, %{"story" => "<p>abc</p>"}, user)
    assert stories(post) == ["<p>abc</p>", "<p>ab</p>", "<p>one</p>"]
  end

  test "an autosave never replaces a saved version or someone else's", %{post: post, user: user} do
    {:ok, _} = Blogs.update_post(post, %{"story" => "<p>saved</p>"}, user)
    {:ok, _} = Blogs.autosave_post(post, %{"story" => "<p>mine</p>"}, user)
    {:ok, _} = Blogs.autosave_post(post, %{"story" => "<p>theirs</p>"}, insert(:user))

    assert stories(post) == ["<p>theirs</p>", "<p>mine</p>", "<p>saved</p>", "<p>one</p>"]
  end

  test "saving what was just autosaved marks that version as saved", %{post: post, user: user} do
    {:ok, _} = Blogs.autosave_post(post, %{"story" => "<p>two</p>"}, user)
    assert [%{saved: false}, _] = PostHistory.list(post)

    {:ok, _} = Blogs.update_post(post, %{"story" => "<p>two</p>"}, user)
    assert [%{story: "<p>two</p>", saved: true}, _] = PostHistory.list(post)
  end

  test "a change made outside the editor is kept too", %{post: post, user: user} do
    {:ok, _} = Blogs.update_post(post, %{"story" => "<p>two</p>"}, user)

    Repo.update_all(from(p in Blogs.Post, where: p.id == ^post.id),
      set: [story: "<p>console</p>"]
    )

    {:ok, _} = Blogs.update_post(post, %{"story" => "<p>three</p>"}, user)

    assert stories(post) == ["<p>three</p>", "<p>console</p>", "<p>two</p>", "<p>one</p>"]
  end

  test "a rejected save keeps nothing", %{post: post, user: user} do
    assert {:error, %Ecto.Changeset{}} = Blogs.update_post(post, %{"title" => ""}, user)
    assert PostHistory.list(post) == []
  end

  test "restoring brings back an earlier version and keeps the current one", ctx do
    %{post: post, user: user} = ctx
    attrs = %{"title" => "Stew", "story" => "<p>two</p>", "summary" => "Cold"}
    {:ok, post} = Blogs.update_post(post, attrs, user)
    [_, old] = PostHistory.list(post)

    assert {:ok, restored} = Blogs.restore_post(post, old, user)
    assert %{title: "Soup", story: "<p>one</p>", summary: "Hot", status: "published"} = restored
    assert {restored.slug, restored.publish_at} == {post.slug, post.publish_at}
    assert stories(post) == ["<p>one</p>", "<p>two</p>", "<p>one</p>"]
  end

  test "restoring a draft leaves it a draft", %{user: user} do
    draft = insert(:post, status: "draft", title: "Hi", story: nil, slug: nil, publish_at: nil)
    {:ok, draft} = Blogs.autosave_post(draft, %{"title" => "Bye", "story" => "<p>x</p>"}, user)
    [_, old] = PostHistory.list(draft)

    assert {:ok, %{status: "draft", title: "Hi", story: nil, slug: nil}} =
             Blogs.restore_post(draft, old, user)
  end

  test "a new draft's history doesn't start with an empty version", ctx do
    {:ok, draft} = Blogs.create_draft_post(ctx.post.blog_id, ctx.user.id)
    {:ok, draft} = Blogs.autosave_post(draft, %{"title" => "Hi"}, ctx.user)
    assert [%{title: "Hi"}] = PostHistory.list(draft)
  end

  test "deleting a post deletes its history", %{post: post, user: user} do
    {:ok, post} = Blogs.update_post(post, %{"story" => "<p>two</p>"}, user)
    {:ok, _} = Blogs.delete_post(post)
    refute Repo.exists?(PostRevision)
  end

  test "an image in an earlier version isn't deleted", %{post: post, user: user} do
    blog = post.blog

    [used, unused] =
      for _ <- 1..2 do
        {:ok, image} =
          Images.create_image(%{
            user_id: user.id,
            blog_id: blog.id,
            type: "post_embed",
            post_id: post.id
          })

        image
      end

    story = ~s(<img src="#{Images.public_url(used, blog)}">)
    {:ok, _} = Blogs.update_post(post, %{"story" => story}, user)
    {:ok, post} = Blogs.update_post(post, %{"story" => "<p>none</p>"}, user)
    Images.enqueue_removed_post_embeds(blog, post.story, post_id: post.id)

    refute_enqueued(worker: Images.DeleteImageWorker, args: %{image_id: used.id})
    assert_enqueued(worker: Images.DeleteImageWorker, args: %{image_id: unused.id})
  end

  defp long_story(ending), do: String.duplicate("<p>Some long paragraph.</p>", 50) <> ending

  test "only the newest version is stored in full", %{post: post, user: user} do
    for n <- 1..3, do: {:ok, _} = Blogs.update_post(post, %{"story" => long_story("#{n}")}, user)
    {:ok, _} = Blogs.autosave_post(post, %{"story" => long_story("4")}, user)
    {:ok, _} = Blogs.autosave_post(post, %{"story" => long_story("5")}, user)

    assert stories(post) == Enum.map([5, 3, 2, 1], &long_story("#{&1}")) ++ ["<p>one</p>"]

    rows = Repo.all(from r in PostRevision, where: r.post_id == ^post.id, order_by: [desc: r.id])
    assert [true, false, false, false, true] == Enum.map(rows, &(&1.story != nil))

    for revision <- PostHistory.list(post) do
      assert PostHistory.get!(post, revision.id).story == revision.story
    end
  end

  describe "clean-up" do
    @weeks_4 4 * 7 * 24 * 60

    defp image(post) do
      {:ok, image} =
        Images.create_image(%{
          user_id: post.user_id,
          blog_id: post.blog_id,
          type: "post_embed",
          post_id: post.id
        })

      image
    end

    defp tag(image, post), do: ~s(<img src="#{Images.public_url(image, post.blog)}">)
    defp clean_up, do: perform_job(ExJagaimoBlog.Blogs.PostHistoryWorker, %{})

    defp deleting?(image),
      do:
        image.id in Enum.map(
          all_enqueued(worker: Images.DeleteImageWorker),
          & &1.args["image_id"]
        )

    setup %{post: post, user: user} do
      [removed, kept] = [image(post), image(post)]
      story = tag(removed, post) <> tag(kept, post)
      {:ok, _} = Blogs.update_post(post, %{"story" => story}, user)
      {:ok, _} = Blogs.autosave_post(post, %{"story" => long_story("draft")}, user)
      {:ok, post} = Blogs.update_post(post, %{"story" => long_story(tag(kept, post))}, user)
      %{post: post, removed: removed, kept: kept, first: story}
    end

    test "waits until nothing has changed for four weeks", %{post: post, user: user} = ctx do
      age(post, @weeks_4 - 60)
      assert :ok = clean_up()
      assert length(stories(post)) == 4

      age(post, @weeks_4 + 60)
      {:ok, _} = Blogs.update_post(post, %{"title" => "New"}, user)
      assert :ok = clean_up()
      assert length(stories(post)) == 5
      refute deleting?(ctx.removed)
    end

    test "then removes autosaves and images the post no longer uses", %{post: post} = ctx do
      age(post, @weeks_4 + 60)
      assert :ok = clean_up()

      assert stories(post) == [post.story, ctx.first, "<p>one</p>"]
      assert deleting?(ctx.removed)
      refute deleting?(ctx.kept)
      assert Repo.reload!(post).story == post.story
    end

    test "keeps the current text even if it was only autosaved, and draft posts", ctx do
      {:ok, draft} = Blogs.create_draft_post(ctx.post.blog_id, ctx.user.id)
      {:ok, _} = Blogs.autosave_post(draft, %{"story" => "<p>a</p>"}, ctx.user)
      age(draft, 6)
      {:ok, _} = Blogs.autosave_post(draft, %{"story" => "<p>b</p>"}, ctx.user)
      age(draft, @weeks_4 + 60)

      assert :ok = clean_up()
      assert stories(draft) == ["<p>b</p>"]
      assert %{status: "draft", story: "<p>b</p>"} = Repo.reload!(draft)
    end

    test "keeps an image that's used somewhere else", %{post: post} = ctx do
      insert(:post, blog: post.blog, story: tag(ctx.removed, post))
      on_page = image(post)
      insert(:page, blog: post.blog, body: tag(on_page, post))
      on_card = image(post)

      insert(:post, blog: post.blog, social_image_url: Images.public_url(on_card, post.blog))

      age(post, @weeks_4 + 60)
      assert :ok = clean_up()
      for image <- [ctx.removed, on_page, on_card], do: refute(deleting?(image))
    end
  end

  describe "unsaved changes to a published post" do
    defp unsaved(post, user), do: post |> Repo.reload!() |> PostHistory.unsaved_changes(user)

    test "are kept aside until they're saved", %{post: post, user: user} do
      assert unsaved(post, user) == nil
      {:ok, _} = Blogs.autosave_post(post, %{"title" => "Sou", "story" => "<p>o</p>"}, user)
      {:ok, _} = Blogs.autosave_post(post, %{"title" => "", "story" => "<p>on</p>"}, user)

      assert %{title: "Soup", story: "<p>one</p>"} = Repo.reload!(post)
      assert %{title: nil, story: "<p>on</p>"} = unsaved(post, user)
      assert stories(post) == ["<p>on</p>", "<p>one</p>"]

      {:ok, _} = Blogs.update_post(post, %{"title" => "New", "story" => "<p>new</p>"}, user)
      assert unsaved(post, user) == nil
      assert stories(post) == ["<p>new</p>", "<p>on</p>", "<p>one</p>"]
    end

    test "can be discarded, and stay in the history", %{post: post, user: user} do
      {:ok, _} = Blogs.autosave_post(post, %{"story" => "<p>oops</p>"}, user)
      PostHistory.discard_unsaved_changes(post, user)

      assert unsaved(post, user) == nil
      assert stories(post) == ["<p>one</p>", "<p>oops</p>", "<p>one</p>"]
    end

    test "are gone once the text is back to what was saved", %{post: post, user: user} do
      {:ok, _} = Blogs.autosave_post(post, %{"story" => "<p>oops</p>"}, user)
      {:ok, _} = Blogs.autosave_post(post, %{"story" => post.story}, user)
      assert unsaved(post, user) == nil
    end

    test "are only for the person who made them", %{post: post, user: user} do
      {:ok, _} = Blogs.autosave_post(post, %{"story" => "<p>mine</p>"}, user)
      assert unsaved(post, insert(:user)) == nil
    end

    test "survive the clean-up, with their images", %{post: post, user: user} do
      image = image(post)
      {:ok, _} = Blogs.autosave_post(post, %{"story" => tag(image, post)}, user)
      age(post, @weeks_4 + 60)
      assert :ok = clean_up()
      assert unsaved(post, user).story == tag(image, post)
      refute deleting?(image)
    end
  end
end
