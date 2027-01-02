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
      set: [inserted_at: time]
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
end
