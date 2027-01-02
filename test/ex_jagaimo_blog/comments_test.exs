defmodule ExJagaimoBlog.CommentsTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Comments
  alias ExJagaimoBlog.Comments.Comment
  alias ExJagaimoBlog.Repo.Migrations.AddStatusToComments

  # It's loaded already if this test run has just migrated the database.
  Code.ensure_loaded?(AddStatusToComments) ||
    Code.require_file("priv/repo/migrations/20270102190000_add_status_to_comments.exs")

  test "readers see a post's approved comments, oldest first" do
    post = insert(:post)
    second = insert(:comment, commentable_id: post.id, inserted_at: ~N[2007-02-02 00:00:00])
    first = insert(:comment, commentable_id: post.id, inserted_at: ~N[2007-01-01 00:00:00])

    for status <- ["pending", "hidden"],
        do: insert(:comment, commentable_id: post.id, status: status)

    insert(:comment, commentable_id: post.id, trackback_name: "A blog")
    insert(:comment, commentable_id: post.id, commentable_type: "Page")
    insert(:comment)

    assert post |> Comments.list_approved() |> Enum.map(& &1.id) == [first.id, second.id]
    assert length(Comments.list_all(post)) == 4
  end

  test "a new comment waits for approval", do: assert(%Comment{}.status == "pending")

  test "comments are hidden and approved within a blog" do
    post = insert(:post)
    comment = insert(:comment, commentable_id: post.id)

    assert {:ok, %{status: "hidden"}} =
             post.blog |> Comments.get_comment!(comment.id) |> Comments.hide()

    assert {:ok, %{status: "approved"}} = comment |> Repo.reload!() |> Comments.approve()

    assert_raise Ecto.NoResultsError, fn ->
      Comments.get_comment!(insert(:blog), comment.id)
    end
  end

  # The old blog put its owner's account on comments from visitors, too.
  test "the name given with a comment is its author's, before the account's" do
    jason = build(:user, name: "Jason")
    assert Comment.author_name(%Comment{visitor_name: "Ron", user: jason}) == "Ron"
    assert Comment.author_name(%Comment{visitor_name: " ", user: jason}) == "Jason"
    assert Comment.author_name(%Comment{visitor_name: nil, user: nil}) == nil
  end

  test "any_approved?/1 is about a blog's published posts" do
    post = insert(:post)
    refute Comments.any_approved?(post.blog)
    insert(:comment, commentable_id: post.id, status: "pending")
    insert(:comment, commentable_id: insert(:post, blog: post.blog, status: "draft").id)
    refute Comments.any_approved?(post.blog)
    insert(:comment, commentable_id: post.id)
    assert Comments.any_approved?(post.blog)
  end

  test "the migration approves old comments, but not link spam or automatic notices" do
    post = insert(:post, blog: insert(:blog, host: "blog.example.com"))
    links = String.duplicate(~s(<a href="http://x.example">x</a> ), 3)

    old = fn attrs ->
      insert(:comment, [commentable_id: post.id, status: "pending"] ++ attrs)
    end

    real = [
      old.(title_url: "http://blog.example.com/", visitor_name: nil, user: insert(:user)),
      old.(title_url: "http://visitor.example/archive/1", visitor_name: "Ron"),
      old.(title_url: nil, comment: "No links")
    ]

    spam = old.(comment: links)

    automatic = [
      old.(title_url: "http://blog.example.com/archive/2005/1/1/1.aspx"),
      old.(title_url: nil, visitor_name: ""),
      old.(trackback_name: "PingBack")
    ]

    for sql <- AddStatusToComments.sql(), do: Repo.query!(sql)

    for comment <- real, do: assert(Repo.reload!(comment).status == "approved")
    assert Repo.reload!(spam).status == "pending"

    for comment <- automatic do
      assert %{status: "pending", trackback_name: <<_, _::binary>>} = Repo.reload!(comment)
    end
  end
end
