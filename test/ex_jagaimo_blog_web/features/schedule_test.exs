defmodule ExJagaimoBlogWeb.Features.ScheduleTest do
  @moduledoc "Real-browser tests for choosing when a draft is published."
  use ExJagaimoBlogWeb.FeatureCase, async: true

  alias ExJagaimoBlog.Repo

  setup %{conn: conn} do
    user = insert(:user, name: "Potato Fan")
    blog = insert(:blog, host: "post-embed-test.example.com", time_zone: "Asia/Tokyo")
    insert(:authorship, user: user, blog: blog)

    post =
      insert(:post,
        blog: blog,
        user: user,
        title: "Soon",
        slug: nil,
        status: "draft",
        publish_at: nil
      )

    host = "#{blog.host}.localtest.me"
    token = ExJagaimoBlog.Accounts.generate_user_session_token(user)

    conn =
      PhoenixTest.Playwright.add_session_cookie(
        conn,
        [value: %{user_token: token}, domain: host, path: "/"],
        ExJagaimoBlogWeb.Endpoint.session_options()
      )

    %{conn: visit(conn, "http://#{host}:4002/posts/#{post.id}/edit"), post: post}
  end

  test "an author picks a time, changes the text, and cancels", %{conn: conn, post: post} do
    conn =
      conn
      |> refute_has("#post_scheduled_at:visible")
      |> choose("Schedule for later")
      |> assert_has("#post_scheduled_at:visible")
      |> evaluate("document.querySelector('#post_scheduled_at').value = '2100-01-05T09:00'")
      |> click("button.btn-soft", "Save")
      |> assert_has("body", text: "January 5, 2100, 9:00 AM (Asia/Tokyo)")

    assert %{status: "draft", scheduled_at: ~U[2100-01-05 00:00:00Z]} = Repo.reload!(post)

    conn =
      conn
      |> click("a", "Edit")
      |> assert_has("#scheduled-notice")
      |> assert_has("#post_scheduled_at:visible")
      |> fill_in("Title", with: "Sooner")
      |> click("button.btn-soft", "Save")
      |> assert_has("h1", text: "Sooner")

    assert %{title: "Sooner", scheduled_at: %{}} = Repo.reload!(post)

    conn
    |> click("a", "Edit")
    |> click("#scheduled-notice a", "Cancel schedule")
    |> refute_has("#scheduled-notice")

    assert %{status: "draft", scheduled_at: nil} = Repo.reload!(post)
  end

  test "leaving without saving the chosen time shows the warning", %{conn: conn} do
    conn
    |> choose("Schedule for later")
    |> click("a", "Back")
    |> assert_has("#unsaved-changes-modal[open]")
  end

  test "cancelling with unsaved changes asks first, then still cancels", %{conn: conn, post: post} do
    at = ~U[2100-01-05 00:00:00Z]
    post |> Ecto.Changeset.change(scheduled_at: at) |> Repo.update!()

    conn
    |> evaluate("window.location.reload()")
    |> assert_has("#scheduled-notice")
    |> assert_has(".ProseMirror")
    |> fill_in("Title", with: "Changed")
    |> click("#scheduled-notice a", "Cancel schedule")
    |> click("#unsaved-changes-modal button", "Revert changes")
    |> refute_has("#scheduled-notice")

    assert %{title: "Soon", scheduled_at: nil} = Repo.reload!(post)
  end
end
