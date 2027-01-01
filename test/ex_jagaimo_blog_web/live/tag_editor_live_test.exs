defmodule ExJagaimoBlogWeb.TagEditorLiveTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlogWeb.TagEditorLive

  defp mount_live(conn, session) do
    live_isolated(conn, TagEditorLive, session: session)
  end

  defp base_session(overrides) do
    Map.merge(%{"form_id" => "post-form"}, overrides)
  end

  describe "mount/3 authorization" do
    test "allows a blog author to mount", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _view, html} =
        mount_live(conn, base_session(%{"user_id" => user.id, "blog_id" => blog.id}))

      refute html =~ "not authorized"
    end

    test "allows a system admin who is not an author to mount", %{conn: conn} do
      user = insert(:user, is_admin: true)
      blog = insert(:blog)

      {:ok, _view, html} =
        mount_live(conn, base_session(%{"user_id" => user.id, "blog_id" => blog.id}))

      refute html =~ "not authorized"
    end

    test "refuses a user who is neither an author nor an admin", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, _view, html} =
        mount_live(conn, base_session(%{"user_id" => user.id, "blog_id" => blog.id}))

      assert html =~ "not authorized"
    end
  end

  describe "initial tags" do
    test "seeds tags from pending_tags", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _view, html} =
        mount_live(
          conn,
          base_session(%{
            "user_id" => user.id,
            "blog_id" => blog.id,
            "pending_tags" => "Food, Travel"
          })
        )

      assert html =~ "Food"
      assert html =~ "Travel"
      assert html =~ ~s(value="Food,Travel")
    end

    test "has no tags when pending_tags is absent", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _view, html} =
        mount_live(conn, base_session(%{"user_id" => user.id, "blog_id" => blog.id}))

      assert html =~ ~s(value="")
    end
  end

  describe "adding a tag" do
    setup %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, view, _html} =
        mount_live(conn, base_session(%{"user_id" => user.id, "blog_id" => blog.id}))

      %{view: view}
    end

    test "adds a typed tag on submit, and clears the input", %{view: view} do
      html = view |> form("#tag-editor-form", %{name: "Food"}) |> render_submit()

      assert html =~ "Food"
      assert html =~ ~s(value="Food")
      assert html =~ ~s(id="tag-editor-input" name="name" value="")
    end

    test "adds a clicked suggestion using its exact (possibly different) casing", %{view: view} do
      insert(:tag, name: "Food")

      view |> form("#tag-editor-form", %{name: "foo"}) |> render_change()
      html = view |> element("button[phx-value-name='Food']") |> render_click()

      assert html =~ ~s(value="Food")
    end

    test "trims whitespace and strips a trailing comma from a typed name", %{view: view} do
      html = view |> form("#tag-editor-form", %{name: " Food, "}) |> render_submit()

      assert html =~ ~s(value="Food")
    end

    test "is a no-op for a blank name", %{view: view} do
      html = view |> form("#tag-editor-form", %{name: "   "}) |> render_submit()

      assert html =~ ~s(value="")
    end

    test "doesn't add a duplicate, case-insensitively", %{view: view} do
      view |> form("#tag-editor-form", %{name: "Food"}) |> render_submit()
      html = view |> form("#tag-editor-form", %{name: "food"}) |> render_submit()

      assert html =~ ~s(value="Food")
      refute html =~ ~s(value="Food,food")
    end

    test "adds more than one tag, each as its own chip, in order", %{view: view} do
      view |> form("#tag-editor-form", %{name: "Food"}) |> render_submit()
      html = view |> form("#tag-editor-form", %{name: "Travel"}) |> render_submit()

      assert html =~ ~s(value="Food,Travel")
    end
  end

  describe "removing a tag" do
    test "removes a tag by name", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, view, _html} =
        mount_live(
          conn,
          base_session(%{
            "user_id" => user.id,
            "blog_id" => blog.id,
            "pending_tags" => "Food, Travel"
          })
        )

      html = view |> element("button[phx-value-name='Food']", "×") |> render_click()

      refute html =~ ~s(value="Food,Travel")
      assert html =~ ~s(value="Travel")
    end
  end

  describe "suggestions" do
    setup %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, view, _html} =
        mount_live(conn, base_session(%{"user_id" => user.id, "blog_id" => blog.id}))

      %{view: view}
    end

    test "shows matching tag names as the user types", %{view: view} do
      insert(:tag, name: "Food")
      insert(:tag, name: "Travel")

      html = view |> form("#tag-editor-form", %{name: "foo"}) |> render_change()

      assert html =~ "Food"
      refute html =~ "Travel"
    end

    test "suggests a tag regardless of which blog's posts use it", %{view: view} do
      # The global Tags table isn't scoped per blog -- this view's own
      # blog has no posts using "Food" at all, but it's still suggested.
      insert(:tag, name: "Food")

      html = view |> form("#tag-editor-form", %{name: "foo"}) |> render_change()

      assert html =~ "Food"
    end

    test "excludes a tag that's already been added", %{view: view} do
      insert(:tag, name: "Food")

      view |> form("#tag-editor-form", %{name: "Food"}) |> render_submit()
      html = view |> form("#tag-editor-form", %{name: "foo"}) |> render_change()

      refute html =~ "<li"
    end

    test "clears suggestions once the input is blank", %{view: view} do
      insert(:tag, name: "Food")

      view |> form("#tag-editor-form", %{name: "foo"}) |> render_change()
      html = view |> form("#tag-editor-form", %{name: ""}) |> render_change()

      refute html =~ "<li"
    end
  end
end
