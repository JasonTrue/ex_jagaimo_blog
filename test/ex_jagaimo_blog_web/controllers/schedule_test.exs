defmodule ExJagaimoBlogWeb.ScheduleTest do
  use ExJagaimoBlogWeb.ConnCase

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.PublishWorker
  alias ExJagaimoBlog.Readonly
  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.WebSub

  # 9am on 5 January 2100 in Tokyo.
  @later %{
    "title" => "Soon",
    "story" => "<p>Hi</p>",
    "when" => "later",
    "scheduled_at" => "2100-01-05T09:00"
  }
  @at ~U[2100-01-05 00:00:00Z]

  setup %{conn: conn} do
    test = self()
    Application.put_env(:ex_jagaimo_blog, WebSub, enabled: true)

    Application.put_env(:ex_jagaimo_blog, :websub_request_fn, fn %{body: body}, _pool ->
      send(test, {:pinged, URI.decode_query(body)["hub.topic"]})
      {:ok, %Finch.Response{status: 204, body: ""}}
    end)

    on_exit(fn ->
      Application.put_env(:ex_jagaimo_blog, WebSub, enabled: false)
      Application.delete_env(:ex_jagaimo_blog, :websub_request_fn)
      Readonly.reset!()
    end)

    user = insert(:user)
    blog = insert(:blog, time_zone: "Asia/Tokyo")
    insert(:authorship, user: user, blog: blog)
    {:ok, post} = Blogs.create_draft_post(blog.id, user.id)
    visitor = %{conn | host: blog.host}
    %{blog: blog, post: post, visitor: visitor, author: log_in_user(visitor, user)}
  end

  defp schedule(ctx, attrs \\ @later), do: put(ctx.author, ~p"/posts/#{ctx.post}", post: attrs)

  test "an author schedules a post in the blog's time zone", ctx do
    assert ctx.author |> get(~p"/posts/#{ctx.post}/edit") |> html_response(200) =~
             ~r/type="datetime-local"/

    conn = schedule(ctx)
    assert redirected_to(conn) == "/posts/#{ctx.post.id}/preview"
    assert Repo.reload!(ctx.post).scheduled_at == @at

    for path <- ["/posts/drafts", "/posts/#{ctx.post.id}/preview", "/posts/#{ctx.post.id}/edit"] do
      assert ctx.author |> get(path) |> html_response(200) =~ "January 5, 2100, 9:00 AM",
             "no time on #{path}"
    end

    assert ctx.author |> get(~p"/posts/#{ctx.post}/edit") |> html_response(200) =~
             ~s(value="2100-01-05T09:00")
  end

  test "readers don't see it, and nobody is told, until it's published", ctx do
    schedule(ctx)

    for path <- ["/", "/archive", "/feed.atom", "/sitemap.xml"],
        do: refute(ctx.visitor |> get(path) |> response(200) =~ "Soon")

    assert_error_sent 404, fn -> get(ctx.visitor, ~p"/posts/#{ctx.post}") end
    refute_receive {:pinged, _}, 100

    at = DateTime.utc_now() |> DateTime.add(-1) |> DateTime.truncate(:second)
    ctx.post |> Repo.reload!() |> Ecto.Changeset.change(scheduled_at: at) |> Repo.update!()
    assert :ok = perform_job(PublishWorker, %{post_id: ctx.post.id})

    for scheme <- ~w(http https), path <- ~w(feed archive) do
      url = "#{scheme}://#{ctx.blog.host}/#{path}.atom"
      assert_receive {:pinged, ^url}, 500
    end

    assert ctx.visitor |> get("/feed.atom") |> response(200) =~ "Soon"
  end

  test "editing a scheduled post keeps its time, and tells nobody", ctx do
    schedule(ctx)
    schedule(ctx, %{"title" => "Better", "story" => "<p>Hi</p>"})
    assert %{title: "Better", scheduled_at: @at, status: "draft"} = Repo.reload!(ctx.post)
    refute_receive {:pinged, _}, 100
  end

  test "it can be published now instead", ctx do
    schedule(ctx)
    conn = schedule(ctx, %{"when" => "now", "scheduled_at" => "2100-01-05T09:00"})
    assert %{status: "published", scheduled_at: nil} = post = Repo.reload!(ctx.post)
    assert redirected_to(conn) =~ post.slug
    assert_receive {:pinged, _}, 500
  end

  test "a time that's missing or has passed is explained, and the rest kept", ctx do
    for time <- ["", "2001-01-01T09:00", "nonsense"] do
      html = ctx |> schedule(%{@later | "scheduled_at" => time}) |> html_response(200)
      assert html =~ "Choose a date and time in the future."
      assert html =~ ~s(value="Soon")
      assert html =~ ~r/value="later"[^>]* checked|checked[^>]* value="later"/
    end

    assert %{scheduled_at: nil, status: "draft"} = Repo.reload!(ctx.post)
  end

  test "an author can cancel, which a visitor or a read-only site can't", ctx do
    schedule(ctx)
    path = ~p"/posts/#{ctx.post}/schedule"

    assert ctx.visitor |> delete(path) |> redirected_to() =~ "/users/log-in"
    Readonly.enable()
    delete(ctx.author, path)
    assert Repo.reload!(ctx.post).scheduled_at == @at
    Readonly.disable()

    assert ctx.author |> delete(path) |> redirected_to() == "/posts/#{ctx.post.id}/edit"
    assert %{scheduled_at: nil, status: "draft"} = Repo.reload!(ctx.post)
  end

  test "a published post has no publishing choices, and can't be scheduled", ctx do
    {:ok, post} = Blogs.update_post(ctx.post, %{"title" => "Live", "story" => "<p>Hi</p>"})
    refute ctx.author |> get(~p"/posts/#{post}/edit") |> html_response(200) =~ "datetime-local"

    put(ctx.author, ~p"/posts/#{post}", post: %{@later | "title" => "Edited"})
    assert %{status: "published", scheduled_at: nil, title: "Edited"} = Repo.reload!(post)
  end
end
