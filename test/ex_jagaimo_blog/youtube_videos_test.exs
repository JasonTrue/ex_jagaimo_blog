defmodule ExJagaimoBlog.YoutubeVideosTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Accounts
  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Pages

  @video ~s(<div data-youtube-video=""><iframe src="https://www.youtube-nocookie.com/embed/4-NKEJfnKTU"></iframe></div>)

  test "saving a post records whether it has a video" do
    post = insert(:post)
    refute post.has_youtube_video

    {:ok, post} = Blogs.update_post(post, %{"story" => "<p>a</p>" <> @video})
    assert Repo.reload!(post).has_youtube_video

    {:ok, post} = Blogs.update_post(post, %{"title" => "Another title"})
    assert Repo.reload!(post).has_youtube_video

    # Only a player counts, not text or a link.
    text = ~s(<p>youtube-nocookie.com/embed/ <a href="https://www.youtube.com/embed/x">a</a></p>)
    {:ok, post} = Blogs.update_post(post, %{"story" => text})
    refute Repo.reload!(post).has_youtube_video
  end

  test "so does autosaving a draft, but a request can't set it" do
    draft = insert(:post, status: "draft")
    {:ok, draft} = Blogs.autosave_post(draft, %{"has_youtube_video" => true, "story" => "a"})
    refute Repo.reload!(draft).has_youtube_video

    {:ok, draft} = Blogs.autosave_post(draft, %{"story" => @video})
    assert Repo.reload!(draft).has_youtube_video
  end

  test "a blog has videos if a published post or page does" do
    blog = insert(:blog)
    refute Blogs.has_youtube_videos?(blog)

    {:ok, _} =
      Blogs.autosave_post(insert(:post, blog: blog, status: "draft"), %{"story" => @video})

    {:ok, _} = Blogs.update_post(insert(:post), %{"story" => @video})
    {:ok, page} = Pages.create_page(blog, %{"title" => "About", "body" => @video})
    refute Blogs.has_youtube_videos?(blog)

    {:ok, page} = Pages.update_page(page, %{"published" => true})
    assert Blogs.has_youtube_videos?(blog)

    {:ok, _} = Pages.update_page(page, %{"body" => "<p>None</p>"})
    refute Blogs.has_youtube_videos?(blog)

    {:ok, _} = Blogs.update_post(insert(:post, blog: blog), %{"story" => @video})
    assert Blogs.has_youtube_videos?(blog)
  end

  test "or if one of its authors has one in their biography" do
    blog = insert(:blog)
    [author, other] = insert_pair(:user)
    insert(:authorship, blog: blog, user: author)
    insert(:authorship, blog: insert(:blog), user: other)

    {:ok, other} = Accounts.update_user_bio(other, %{"bio" => @video})
    assert other.has_youtube_video
    refute Blogs.has_youtube_videos?(blog)

    {:ok, author} = Accounts.update_user_bio(author, %{"bio" => @video})
    assert Blogs.has_youtube_videos?(blog)

    {:ok, _} = Accounts.update_user_bio(author, %{"bio" => ""})
    refute Blogs.has_youtube_videos?(blog)
  end
end
