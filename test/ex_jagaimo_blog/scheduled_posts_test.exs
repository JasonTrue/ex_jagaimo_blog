defmodule ExJagaimoBlog.ScheduledPostsTest do
  use ExJagaimoBlog.DataCase

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.PostHistory
  alias ExJagaimoBlog.Blogs.PublishWorker
  alias ExJagaimoBlog.Readonly
  alias ExJagaimoBlog.RelatedPosts
  alias ExJagaimoBlog.TimeZones

  @attrs %{"title" => "Soon", "story" => "<p>Saved</p>", "tags" => "Food"}

  setup do
    blog = insert(:blog, time_zone: "Asia/Tokyo")
    user = insert(:user)
    {:ok, draft} = Blogs.create_draft_post(blog.id, user.id)
    at = DateTime.utc_now() |> DateTime.add(1, :day) |> DateTime.truncate(:second)
    on_exit(&Readonly.reset!/0)
    %{blog: blog, user: user, draft: draft, at: at}
  end

  defp schedule(ctx) do
    {:ok, post} = Blogs.schedule_post(ctx.draft, @attrs, ctx.at, ctx.user)
    post
  end

  # As if the planned time had come.
  defp make_due(post) do
    at = DateTime.utc_now() |> DateTime.add(-5) |> DateTime.truncate(:second)
    post |> Ecto.Changeset.change(scheduled_at: at) |> Repo.update!()
  end

  defp publish(post), do: perform_job(PublishWorker, %{post_id: post.id})

  test "reads a local time in a zone" do
    assert TimeZones.from_local("2027-01-05T09:00", "Asia/Tokyo") ==
             {:ok, ~U[2027-01-05 00:00:00Z]}

    assert TimeZones.from_local("2027-07-05T09:00", "America/Los_Angeles") ==
             {:ok, ~U[2027-07-05 16:00:00Z]}

    # Skipped when the clocks go forward, and shown twice when they go back.
    assert TimeZones.from_local("2027-03-14T02:30", "America/Los_Angeles") ==
             {:ok, ~U[2027-03-14 10:00:00Z]}

    assert TimeZones.from_local("2027-11-07T01:30", "America/Los_Angeles") ==
             {:ok, ~U[2027-11-07 08:30:00Z]}

    for bad <- ["", nil, "tomorrow"],
        do: assert(TimeZones.from_local(bad, "Asia/Tokyo") == :error)
  end

  test "a scheduled post stays a draft until then", ctx do
    post = schedule(ctx)

    assert %{status: "draft", scheduled_at: at, publish_at: nil, slug: nil} = post
    assert at == ctx.at
    assert_enqueued(worker: PublishWorker, args: %{post_id: post.id}, scheduled_at: ctx.at)
    assert Blogs.feed_posts_for_blog(ctx.blog) == []
  end

  test "scheduling announces nothing", ctx do
    schedule(ctx)
    assert [%{worker: "ExJagaimoBlog.Blogs.PublishWorker"}] = all_enqueued()
  end

  test "needs a title, a story and a time to come", ctx do
    past = DateTime.add(DateTime.utc_now(), -60)

    for {attrs, at, field} <- [
          {%{@attrs | "title" => ""}, ctx.at, :title},
          {%{@attrs | "story" => ""}, ctx.at, :story},
          {@attrs, past, :scheduled_at},
          {@attrs, nil, :scheduled_at}
        ] do
      assert {:error, changeset} = Blogs.schedule_post(ctx.draft, attrs, at, ctx.user)
      assert Map.has_key?(errors_on(changeset), field)
    end

    assert all_enqueued() == []
  end

  test "is published with its planned time, in the blog's zone", ctx do
    post = ctx |> schedule() |> make_due()
    assert :ok = publish(post)

    live = Repo.reload!(post)
    assert %{status: "published", scheduled_at: nil, slug: "soon", time_zone: "Asia/Tokyo"} = live
    assert live.publish_at == post.scheduled_at
    assert [%{id: id}] = Blogs.feed_posts_for_blog(ctx.blog)
    assert id == post.id
    assert_enqueued(worker: RelatedPosts.RefreshWorker)
  end

  test "isn't published early, twice, or after being cancelled or deleted", ctx do
    post = schedule(ctx)
    assert {:snooze, seconds} = publish(post)
    assert seconds in 86_000..86_401

    {:ok, draft} = Blogs.cancel_schedule(post)
    assert draft.scheduled_at == nil
    assert :ok = publish(draft)
    assert Repo.reload!(draft).status == "draft"

    {:ok, post} = Blogs.schedule_post(draft, @attrs, ctx.at, ctx.user)
    post = make_due(post)
    assert :ok = publish(post)
    live = Repo.reload!(post)
    assert :ok = publish(post)
    assert Repo.reload!(post) == live

    {:ok, _} = Blogs.delete_post(live)
    assert :ok = publish(post)
  end

  test "a new time replaces the old one", ctx do
    later = DateTime.add(ctx.at, 1, :day)
    {:ok, post} = ctx |> schedule() |> Blogs.schedule_post(%{}, later, ctx.user)
    assert post.scheduled_at == later
    assert_enqueued(worker: PublishWorker, scheduled_at: later)
  end

  test "waits while the site is read-only", ctx do
    post = ctx |> schedule() |> make_due()
    Readonly.enable()
    assert {:snooze, 60} = publish(post)
    assert Repo.reload!(post).status == "draft"

    Readonly.disable()
    assert :ok = publish(post)
    assert Repo.reload!(post).publish_at == post.scheduled_at
  end

  test "unsaved changes don't go live, and aren't lost", ctx do
    post = ctx |> schedule() |> make_due()
    {:ok, _} = Blogs.autosave_post(post, %{"story" => "<p>Half a sen</p>"}, ctx.user)
    assert :ok = publish(post)

    live = Repo.reload!(post)
    assert live.story == "<p>Saved</p>"
    assert PostHistory.unsaved_changes(live, ctx.user).story == "<p>Half a sen</p>"
  end

  test "an earlier version without a title can't be restored to a scheduled post", ctx do
    {:ok, _} = Blogs.autosave_post(ctx.draft, %{"story" => "<p>No title yet</p>"}, ctx.user)
    post = schedule(ctx)
    oldest = post |> PostHistory.list() |> List.last()
    assert oldest.title == nil
    assert {:error, %Ecto.Changeset{}} = Blogs.restore_post(post, oldest, ctx.user)
  end

  test "publishing now ends the schedule", ctx do
    {:ok, post} = ctx |> schedule() |> Blogs.update_post(%{}, ctx.user)
    assert %{status: "published", scheduled_at: nil} = post
    assert DateTime.diff(DateTime.utc_now(), post.publish_at) < 5
  end

  test "a post published before gets the new date and keeps its name", ctx do
    {:ok, post} = Blogs.update_post(ctx.draft, @attrs, ctx.user)
    {:ok, draft} = Blogs.unpublish_post(post)
    {:ok, post} = Blogs.schedule_post(draft, %{"title" => "New title"}, ctx.at, ctx.user)
    post = make_due(post)
    assert :ok = publish(post)
    assert %{slug: "soon", publish_at: at} = Repo.reload!(post)
    assert at == post.scheduled_at
  end
end
