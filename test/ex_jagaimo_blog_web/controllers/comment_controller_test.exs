defmodule ExJagaimoBlogWeb.CommentControllerTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlog.Repo

  setup %{conn: conn} do
    blog = insert(:blog)
    author = insert(:user)
    insert(:authorship, user: author, blog: blog)
    post = insert(:post, blog: blog, slug: "potato", publish_at: ~U[2007-05-01 00:00:00Z])
    conn = %{conn | host: blog.host}

    comment =
      insert(:comment,
        commentable_id: post.id,
        visitor_name: "<i>Ron</i>",
        title_url: "https://ron.example",
        comment: "<p>Tasty!</p><script>alert(1)</script>",
        inserted_at: ~N[2007-05-02 10:00:00]
      )

    %{conn: conn, author: log_in_user(conn, author), blog: blog, post: post, comment: comment}
  end

  defp page(conn), do: conn |> get("/archive/2007/5/1/potato") |> html_response(200)
  defp comments(html), do: html |> Floki.parse_document!() |> Floki.find("[data-comments] li")

  test "a post's page shows its comments", ctx do
    html = page(ctx.conn)
    assert [comment] = comments(html)
    assert Floki.attribute(comment, "id") == ["comment-#{ctx.comment.id}"]
    assert Floki.text(comment) =~ "<i>Ron</i>"
    assert Floki.text(comment) =~ "May 2, 2007"
    assert Floki.raw_html(comment) =~ "<p>Tasty!</p>"
    refute html =~ "alert(1)"
    refute html =~ "ron.example"
    assert Floki.find(comment, "a[data-method], form, button") == []
  end

  test "there's no heading without comments, and hidden ones are only for authors", ctx do
    author_page = ctx.author |> put(~p"/comments/#{ctx.comment}/hide")
    assert redirected_to(author_page) == "/archive/2007/5/1/potato#comment-#{ctx.comment.id}"
    assert Repo.reload!(ctx.comment).status == "hidden"

    refute page(ctx.conn) =~ "data-comments"

    assert [comment] = ctx.author |> page() |> comments()
    assert Floki.text(comment) =~ "Only authors can see this"

    ctx.author |> put(~p"/comments/#{ctx.comment}/approve") |> redirected_to()
    assert [_] = ctx.conn |> page() |> comments()
  end

  test "only the blog's authors can hide or approve", ctx do
    other_author = insert(:authorship).user
    other = insert(:comment, commentable_id: insert(:post).id)

    for conn <- [ctx.conn, log_in_user(ctx.conn, other_author)], action <- ["hide", "approve"] do
      assert put(conn, "/comments/#{ctx.comment.id}/#{action}").status in [302, 403]
      assert Repo.reload!(ctx.comment).status == "approved"
    end

    assert_error_sent 404, fn -> put(ctx.author, ~p"/comments/#{other}/hide") end
    assert Repo.reload!(other).status == "approved"
  end

  test "the privacy policy mentions comments if the blog shows any", ctx do
    policy = fn -> ctx.conn |> get(~p"/privacy-policy") |> html_response(200) end
    assert policy.() =~ "comments"
    put(ctx.author, ~p"/comments/#{ctx.comment}/hide")
    refute policy.() =~ "comments"
  end
end
