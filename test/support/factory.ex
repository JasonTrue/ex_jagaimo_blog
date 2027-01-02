defmodule ExJagaimoBlog.Factory do
  @moduledoc """
    Test fixtures
  """
  use ExMachina.Ecto, repo: ExJagaimoBlog.Repo

  def user_factory do
    %ExJagaimoBlog.Accounts.User{
      name: Faker.Person.name(),
      email: sequence(:email, &"user#{&1}@example.com")
    }
  end

  def blog_factory do
    %ExJagaimoBlog.Blogs.Blog{
      name: Faker.Lorem.sentence(),
      host: sequence(:blog_host, &"blog#{&1}.example.com")
    }
  end

  # Built directly as a struct (not through Post.changeset/2), so status
  # must be set explicitly -- the schema's "draft" default would otherwise
  # apply, silently hiding every fixture post from the published-only
  # listing/show/feed queries. A test that wants an actual draft overrides
  # this: insert(:post, status: "draft").
  def post_factory do
    %ExJagaimoBlog.Blogs.Post{
      title: Faker.Lorem.sentence(),
      user: build(:user),
      blog: build(:blog),
      story: html_story(),
      approved: true,
      slug: sequence(:post_slug, &"post-slug-#{&1}"),
      alternate_id: nil,
      publish_at: DateTime.utc_now(),
      status: "published"
    }
  end

  def tag_factory do
    %ExJagaimoBlog.Tags.Tag{
      name: sequence(:tag_name, &"tag-#{&1}"),
      taggings_count: 0
    }
  end

  def authorship_factory do
    %ExJagaimoBlog.Blogs.Authorship{
      user: build(:user),
      blog: build(:blog)
    }
  end

  def page_factory do
    %ExJagaimoBlog.Pages.Page{
      blog: build(:blog),
      title: "A page",
      slug: sequence(:page_slug, &"page-#{&1}"),
      body: "<p>Some text.</p>",
      published: true
    }
  end

  def comment_factory do
    %ExJagaimoBlog.Comments.Comment{
      commentable_type: "Post",
      commentable_id: 0,
      visitor_name: "A reader",
      comment: "<p>Nice post.</p>",
      status: "approved"
    }
  end

  def html_story do
    Faker.Lorem.paragraphs()
    |> Enum.map_join("\n\n", fn p -> "<p>#{p}</p>" end)
  end
end
