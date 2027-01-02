defmodule ExJagaimoBlogWeb.Helpers.SocialCardHelperTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlog.Images
  alias ExJagaimoBlogWeb.Helpers.SocialCardHelper

  defp conn_for(blog) do
    build_conn()
    |> Map.put(:host, blog.host)
    |> assign(:blog, blog)
  end

  defp preloaded(post), do: post |> ExJagaimoBlog.Repo.preload([:user, :tags, :blog])

  describe "for_post/2" do
    test "falls back to SocialCards' auto-generated summary/image when blank" do
      blog = insert(:blog)

      post =
        insert(:post,
          blog: blog,
          story: ~s(<p>Some story text.</p><img src="https://cdn.example.com/embedded.jpg">),
          summary: nil,
          social_image_url: nil
        )
        |> preloaded()

      card = SocialCardHelper.for_post(conn_for(blog), post)

      assert card.type == "article"
      assert card.title == post.title
      assert card.description == "Some story text."
      assert card.image_url == "https://cdn.example.com/embedded.jpg"
      assert card.author_name == post.user.name
      assert card.published_time == post.publish_at
      assert card.tag_names == Enum.map(post.tags, & &1.name)
    end

    test "falls back to auto-generated summary/image when they're blank strings, not just nil" do
      # A blank string, not nil, is what clearing the manual "Summary"
      # field in the post editor actually submits -- must fall back the
      # same as nil, not render an empty description/no image.
      blog = insert(:blog)

      post =
        insert(:post,
          blog: blog,
          story: ~s(<p>Some story text.</p><img src="https://cdn.example.com/embedded.jpg">),
          summary: "",
          social_image_url: ""
        )
        |> preloaded()

      card = SocialCardHelper.for_post(conn_for(blog), post)

      assert card.description == "Some story text."
      assert card.image_url == "https://cdn.example.com/embedded.jpg"
    end

    test "prefers the post's own summary/social_image_url when set" do
      blog = insert(:blog)

      post =
        insert(:post,
          blog: blog,
          story: ~s(<img src="https://cdn.example.com/embedded.jpg">),
          summary: "A manually-written summary",
          social_image_url: "https://cdn.example.com/manual.jpg"
        )
        |> preloaded()

      card = SocialCardHelper.for_post(conn_for(blog), post)

      assert card.description == "A manually-written summary"
      assert card.image_url == "https://cdn.example.com/manual.jpg"
    end

    test "includes the author's absolute url" do
      blog = insert(:blog)
      post = insert(:post, blog: blog) |> preloaded()

      card = SocialCardHelper.for_post(conn_for(blog), post)

      assert card.author_url =~ "/authors/#{post.user.id}"
    end
  end

  describe "for_website/2" do
    test "uses the text of the blog's About page as the card description" do
      blog = insert(:blog, subheading: "A subheading")
      insert(:page, blog: blog, slug: "about", body: "<p>About <strong>things</strong>.</p>")

      card = SocialCardHelper.for_website(conn_for(blog), blog.name)

      assert card.type == "website"
      assert card.title == blog.name
      assert card.description == "About things."
    end

    test "falls back to the subheading without a published About page that has text" do
      blog = insert(:blog, subheading: "A subheading")
      assert SocialCardHelper.for_website(conn_for(blog), "x").description == "A subheading"

      page = insert(:page, blog: blog, slug: "about", body: "<p>Secret.</p>", published: false)
      assert SocialCardHelper.for_website(conn_for(blog), "x").description == "A subheading"

      {:ok, _} = ExJagaimoBlog.Pages.update_page(page, %{body: "<p></p>", published: true})
      assert SocialCardHelper.for_website(conn_for(blog), "x").description == "A subheading"
    end
  end

  describe "for_author/2" do
    test "falls back to the blog's hero image when the author has no bio photo" do
      blog = insert(:blog)
      user = insert(:user, bio: "<p>A short bio.</p>")

      {:ok, hero_image} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "hero",
          slug: "hero"
        })

      card = SocialCardHelper.for_author(conn_for(blog), user)

      assert card.type == "profile"
      assert card.title == user.name
      assert card.description == "A short bio."
      assert card.image_url == Images.public_url(hero_image, blog)
    end
  end
end
