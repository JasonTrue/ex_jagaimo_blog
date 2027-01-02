defmodule ExJagaimoBlog.BlogsTest do
  use ExJagaimoBlog.DataCase

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.Blog

  @valid_attrs %{name: "A blog", host: "example.com"}
  @update_attrs %{name: "An updated blog", host: "updated.example.com"}
  @invalid_attrs %{name: nil}

  describe "blogs" do
    test "list_blogs/0 returns all blogs" do
      blog = insert(:blog)
      assert Blogs.list_blogs() == [blog]
    end

    test "get_blog!/1 returns the blog with given id" do
      blog = insert(:blog)
      assert Blogs.get_blog!(blog.id) == blog
    end

    test "create_blog/1 with valid data creates a blog" do
      assert {:ok, %Blog{} = blog} = Blogs.create_blog(@valid_attrs)
      assert blog.name == "A blog"
      assert blog.host == "example.com"
    end

    test "create_blog/1 with invalid data returns error changeset" do
      assert {:error, %Ecto.Changeset{}} = Blogs.create_blog(@invalid_attrs)
    end

    test "update_blog/2 with valid data updates the blog" do
      blog = insert(:blog)
      assert {:ok, %Blog{} = blog} = Blogs.update_blog(blog, @update_attrs)
      assert blog.name == "An updated blog"
      assert blog.host == "updated.example.com"
    end

    test "update_blog/2 with invalid data returns error changeset" do
      blog = insert(:blog)
      assert {:error, %Ecto.Changeset{}} = Blogs.update_blog(blog, @invalid_attrs)
      assert blog == Blogs.get_blog!(blog.id)
    end

    test "delete_blog/1 deletes the blog" do
      blog = insert(:blog)
      assert {:ok, %Blog{}} = Blogs.delete_blog(blog)
      assert_raise Ecto.NoResultsError, fn -> Blogs.get_blog!(blog.id) end
    end

    test "change_blog/1 returns a blog changeset" do
      blog = insert(:blog)
      assert %Ecto.Changeset{} = Blogs.change_blog(blog)
    end
  end

  describe "get_blog_by_host/2" do
    test "returns the blog matching the host" do
      blog = insert(:blog, host: "match.example.com")
      insert(:blog, host: "other.example.com")

      assert Blogs.get_blog_by_host("match.example.com").id == blog.id
    end

    test "returns nil when no blog matches" do
      insert(:blog, host: "other.example.com")

      assert Blogs.get_blog_by_host("nonexistent.example.com") == nil
    end

    test "matches on a candidate host built from optional_suffixes" do
      blog = insert(:blog, host: "match.example.com")

      assert Blogs.get_blog_by_host("match.example.com.localtest.me",
               optional_suffixes: [".localtest.me"]
             ).id == blog.id
    end
  end

  describe "S3 upload configuration fields" do
    test "defaults s3_auth_mode to instance_profile" do
      blog = insert(:blog)
      assert blog.s3_auth_mode == "instance_profile"
    end

    test "instance_profile mode does not require an access key or secret" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog", s3_auth_mode: "instance_profile"})
      assert changeset.valid?
    end

    test "explicit_keys mode requires an access key id and secret access key" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog", s3_auth_mode: "explicit_keys"})

      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).s3_access_key_id
      assert "can't be blank" in errors_on(changeset).s3_secret_access_key
    end

    test "explicit_keys mode is valid once the key and secret are present" do
      changeset =
        Blog.changeset(%Blog{}, %{
          name: "A blog",
          s3_auth_mode: "explicit_keys",
          s3_access_key_id: "AKIAEXAMPLE",
          s3_secret_access_key: "shh-its-a-secret"
        })

      assert changeset.valid?
    end

    test "rejects an unrecognized s3_auth_mode" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog", s3_auth_mode: "magic"})

      refute changeset.valid?
      assert "is invalid" in errors_on(changeset).s3_auth_mode
    end

    test "s3_bucket_name is castable and persists" do
      blog = insert(:blog)
      assert {:ok, blog} = Blogs.update_blog(blog, %{s3_bucket_name: "my-bucket"})
      assert blog.s3_bucket_name == "my-bucket"
    end

    test "s3_region is castable and persists" do
      blog = insert(:blog)
      assert {:ok, blog} = Blogs.update_blog(blog, %{s3_region: "us-west-2"})
      assert blog.s3_region == "us-west-2"
    end

    test "submitting a blank secret on an update leaves the existing secret unchanged" do
      blog =
        insert(:blog,
          s3_auth_mode: "explicit_keys",
          s3_access_key_id: "AKIAEXAMPLE",
          s3_secret_access_key: "shh-its-a-secret"
        )

      assert {:ok, updated} =
               Blogs.update_blog(blog, %{"s3_secret_access_key" => "", "name" => "Renamed"})

      assert updated.name == "Renamed"
      assert updated.s3_secret_access_key == "shh-its-a-secret"
    end

    test "s3_secret_access_key round-trips through the database encrypted" do
      blog =
        insert(:blog,
          s3_auth_mode: "explicit_keys",
          s3_access_key_id: "AKIAEXAMPLE",
          s3_secret_access_key: "shh-its-a-secret"
        )

      reloaded = Blogs.get_blog!(blog.id)
      assert reloaded.s3_secret_access_key == "shh-its-a-secret"

      %{rows: [[raw]]} =
        ExJagaimoBlog.Repo.query!("SELECT s3_secret_access_key FROM blogs WHERE id = $1", [
          blog.id
        ])

      refute raw == "shh-its-a-secret"
      refute is_nil(raw)
    end
  end

  describe "google_analytics format validation" do
    test "accepts a GA4 measurement id" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog", google_analytics: "G-ABC1234567"})
      assert changeset.valid?
    end

    test "accepts a legacy Universal Analytics id" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog", google_analytics: "UA-12345678-1"})
      assert changeset.valid?
    end

    test "is valid when left blank" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog", google_analytics: ""})
      assert changeset.valid?
    end

    test "rejects a value that doesn't match either format" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog", google_analytics: "12345"})

      refute changeset.valid?

      assert "must be a Google Analytics measurement id (e.g. G-XXXXXXXXXX) or a legacy Universal Analytics id (e.g. UA-XXXXXXXX-X)" in errors_on(
               changeset
             ).google_analytics
    end
  end

  describe "privacy/legal fields" do
    test "company_name, company_address, privacy_contact_email, and jurisdiction are castable and persist" do
      attrs = %{
        name: "A blog",
        host: "example.com",
        company_name: "Example Press K.K.",
        company_address: "1-1 Example, Shibuya-ku, Tokyo",
        privacy_contact_email: "privacy@example.com",
        jurisdiction: "Japan"
      }

      assert {:ok, blog} = Blogs.create_blog(attrs)
      assert blog.company_name == "Example Press K.K."
      assert blog.company_address == "1-1 Example, Shibuya-ku, Tokyo"
      assert blog.privacy_contact_email == "privacy@example.com"
      assert blog.jurisdiction == "Japan"
    end

    test "all four are optional" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog"})
      assert changeset.valid?
    end

    test "rejects a privacy_contact_email that isn't a plausible email address" do
      changeset =
        Blog.changeset(%Blog{}, %{name: "A blog", privacy_contact_email: "not an email"})

      refute changeset.valid?
      assert "must be a valid email address" in errors_on(changeset).privacy_contact_email
    end

    test "is valid when privacy_contact_email is left blank" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog", privacy_contact_email: ""})
      assert changeset.valid?
    end
  end

  describe "cookie_consent_enabled" do
    test "defaults to false" do
      {:ok, blog} = Blogs.create_blog(%{name: "A blog"})
      assert blog.cookie_consent_enabled == false
    end

    test "can be opted into independently of google_analytics" do
      {:ok, blog} =
        Blogs.create_blog(%{
          name: "A blog",
          cookie_consent_enabled: true,
          company_address: "1-1 Example, Shibuya-ku, Tokyo",
          privacy_contact_email: "privacy@example.com",
          jurisdiction: "Japan"
        })

      assert blog.cookie_consent_enabled == true
      assert blog.google_analytics in [nil, ""]
    end

    test "requires company_address, privacy_contact_email, and jurisdiction when enabled" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog", cookie_consent_enabled: true})

      refute changeset.valid?
      errors = errors_on(changeset)
      assert "can't be blank" in errors.company_address
      assert "can't be blank" in errors.privacy_contact_email
      assert "can't be blank" in errors.jurisdiction
    end

    test "those three fields stay optional when not enabled" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog", cookie_consent_enabled: false})
      assert changeset.valid?
    end

    test "is valid when enabled and all three contact fields are present" do
      changeset =
        Blog.changeset(%Blog{}, %{
          name: "A blog",
          cookie_consent_enabled: true,
          company_address: "1-1 Example, Shibuya-ku, Tokyo",
          privacy_contact_email: "privacy@example.com",
          jurisdiction: "Japan"
        })

      assert changeset.valid?
    end
  end

  describe "cookie_consent_required?/1" do
    test "is false when neither google_analytics nor cookie_consent_enabled is set" do
      blog = insert(:blog, google_analytics: nil, cookie_consent_enabled: false)
      refute Blog.cookie_consent_required?(blog)
    end

    test "is true when google_analytics is set" do
      blog = insert(:blog, google_analytics: "G-ABC1234567", cookie_consent_enabled: false)
      assert Blog.cookie_consent_required?(blog)
    end

    test "is true when cookie_consent_enabled is set, even without google_analytics" do
      blog = insert(:blog, google_analytics: nil, cookie_consent_enabled: true)
      assert Blog.cookie_consent_required?(blog)
    end
  end

  describe "get_author!/2" do
    test "returns the user when they have an authorship for the blog" do
      blog = insert(:blog)
      user = insert(:user)
      insert(:authorship, user: user, blog: blog)

      assert Blogs.get_author!(user.id, blog).id == user.id
    end

    test "raises when the user has no authorship for the blog" do
      blog = insert(:blog)
      user = insert(:user)

      assert_raise Ecto.NoResultsError, fn -> Blogs.get_author!(user.id, blog) end
    end

    test "raises when the user has an authorship, but for a different blog" do
      blog = insert(:blog)
      other_blog = insert(:blog)
      user = insert(:user)
      insert(:authorship, user: user, blog: other_blog)

      assert_raise Ecto.NoResultsError, fn -> Blogs.get_author!(user.id, blog) end
    end
  end

  describe "filter_posts_by_user/2" do
    test "returns only the given user's posts" do
      author = insert(:user)
      other_author = insert(:user)
      post = insert(:post, user: author)
      _other_post = insert(:post, user: other_author)

      results =
        Blogs.query_posts()
        |> Blogs.filter_posts_by_user(author)
        |> ExJagaimoBlog.Repo.all()

      assert Enum.map(results, & &1.id) == [post.id]
    end
  end

  describe "list_authored_blogs/1" do
    test "lists only blogs the given user has an authorship for" do
      user = insert(:user)
      authored_blog = insert(:blog)
      insert(:authorship, user: user, blog: authored_blog)
      _other_blog = insert(:blog)

      assert Blogs.list_authored_blogs(user) == [authored_blog]
    end

    test "returns an empty list for a user with no authorships" do
      user = insert(:user)
      insert(:blog)

      assert Blogs.list_authored_blogs(user) == []
    end
  end

  describe "create_draft_post/2" do
    test "creates a draft post without requiring title/story" do
      blog = insert(:blog)
      user = insert(:user)

      assert {:ok, post} = Blogs.create_draft_post(blog.id, user.id)
      assert post.status == "draft"
      assert post.title == nil
      assert post.story == nil
      assert post.blog_id == blog.id
      assert post.user_id == user.id
    end
  end

  describe "autosave_post/2" do
    test "updates a draft without requiring title/story" do
      post = insert(:post, status: "draft", title: nil, story: nil)

      assert {:ok, updated} = Blogs.autosave_post(post, %{"title" => "", "story" => "<p></p>"})
      assert updated.status == "draft"
      assert updated.story == "<p></p>"
    end

    test "leaves a published post as it is" do
      post = insert(:post, status: "published")

      assert {:ok, updated} =
               Blogs.autosave_post(post, %{"title" => "Half a ti", "tags" => "Food"})

      saved = Repo.reload!(post)
      assert {updated.title, saved.title} == {post.title, post.title}
      assert saved.updated_at == Repo.get!(Blogs.Post, post.id).updated_at
      assert Repo.preload(saved, :tags).tags == []
    end

    test "leaves existing tags alone when attrs has no tags key -- the autosave request from tiptap_editor.js never includes one" do
      post = insert(:post, status: "draft")
      {:ok, post} = Blogs.autosave_post(post, %{"tags" => "Food, Travel"})

      assert {:ok, updated} =
               Blogs.autosave_post(post, %{"title" => "Updated title", "story" => post.story})

      assert updated |> Ecto.assoc(:tags) |> Repo.all() |> Enum.map(& &1.name) |> Enum.sort() ==
               ["Food", "Travel"]
    end

    test "still replaces tags when attrs explicitly includes a tags key" do
      post = insert(:post, status: "draft")
      {:ok, post} = Blogs.autosave_post(post, %{"tags" => "Food"})

      assert {:ok, updated} = Blogs.autosave_post(post, %{"tags" => "Travel"})

      assert updated |> Ecto.assoc(:tags) |> Repo.all() |> Enum.map(& &1.name) == ["Travel"]
    end
  end

  describe "adjacent_posts/1" do
    test "finds the nearest published posts on the same blog" do
      blog = insert(:blog)
      at = &DateTime.new!(Date.new!(2010, 4, &1), ~T[10:00:00])

      [_, older, post, newer, _] =
        for d <- 1..5, do: insert(:post, blog: blog, publish_at: at.(d * 3))

      insert(:post, blog: blog, publish_at: at.(8), status: "draft")
      insert(:post, blog: blog, publish_at: nil)
      insert(:post, publish_at: at.(10))

      assert {%{id: older_id}, %{id: newer_id}} = Blogs.adjacent_posts(post)
      assert {older_id, newer_id} == {older.id, newer.id}
    end

    # Imported posts have fractions of a second that the schema doesn't load.
    test "posts less than a second apart are in order, and never link to themselves" do
      blog = insert(:blog)

      [later, earlier, whole] =
        for time <- ["10:00:00.7", "10:00:00.3", "10:00:00"] do
          post = insert(:post, blog: blog)

          Repo.query!("UPDATE posts SET publish_at = $1::text::timestamp WHERE id = $2", [
            "2010-04-27 #{time}",
            post.id
          ])

          Blogs.get_post!(post.id)
        end

      ids = fn post ->
        {older, newer} = Blogs.adjacent_posts(post)
        {older && older.id, newer && newer.id}
      end

      assert ids.(whole) == {nil, earlier.id}
      assert ids.(earlier) == {whole.id, later.id}
      assert ids.(later) == {earlier.id, nil}
    end

    test "posts published at the same moment are still visited one by one" do
      blog = insert(:blog)
      posts = for _ <- 1..3, do: insert(:post, blog: blog, publish_at: ~U[2010-04-27 10:00:00Z])
      [a, b, c] = Enum.sort_by(posts, & &1.id)

      assert {nil, %{id: id}} = Blogs.adjacent_posts(a)
      assert id == b.id
      assert {%{id: id}, nil} = Blogs.adjacent_posts(c)
      assert id == b.id
    end
  end

  describe "post slugs" do
    setup do
      blog = insert(:blog)
      %{blog: blog, user: insert(:user)}
    end

    defp publish_titled(blog, user, title) do
      {:ok, draft} = Blogs.create_draft_post(blog.id, user.id)
      {:ok, post} = Blogs.update_post(draft, %{"title" => title, "story" => "<p>Text</p>"})
      post
    end

    test "a title with no Latin letters or digits still gets a usable slug", ctx do
      assert publish_titled(ctx.blog, ctx.user, "患者付き合い").slug == "post"
      assert publish_titled(ctx.blog, ctx.user, "花見").slug == "post-2"
      assert publish_titled(ctx.blog, ctx.user, "!!!").slug == "post-3"
    end

    test "posts on one blog can share a title", ctx do
      assert publish_titled(ctx.blog, ctx.user, "Weekly notes").slug == "weekly-notes"
      assert publish_titled(ctx.blog, ctx.user, "Weekly notes").slug == "weekly-notes-2"
      assert publish_titled(ctx.blog, ctx.user, "Weekly notes").slug == "weekly-notes-3"
      assert publish_titled(insert(:blog), ctx.user, "Weekly notes").slug == "weekly-notes"
    end

    test "a number that's part of another title isn't mistaken for a clash", ctx do
      assert publish_titled(ctx.blog, ctx.user, "Part 2").slug == "part-2"
      assert publish_titled(ctx.blog, ctx.user, "Part").slug == "part"
      assert publish_titled(ctx.blog, ctx.user, "Part").slug == "part-3"
    end

    test "a draft has no slug until it's published, and then gets one from its final title",
         ctx do
      {:ok, draft} = Blogs.create_draft_post(ctx.blog.id, ctx.user.id)
      assert {:ok, %{slug: nil} = draft} = Blogs.autosave_post(draft, %{"title" => "My"})

      assert {:ok, post} =
               Blogs.update_post(draft, %{"title" => "My trip to Kyoto", "story" => "<p>x</p>"})

      assert post.slug == "my-trip-to-kyoto"
    end

    test "a draft that already had a slug gets a new one when first published", ctx do
      attrs = %{blog: ctx.blog, user: ctx.user, status: "draft", publish_at: nil}
      partial = insert(:post, Map.merge(attrs, %{slug: "my", title: "My"}))
      same = insert(:post, Map.merge(attrs, %{slug: "a-title", title: "A title"}))

      assert {:ok, %{slug: "my-trip"}} = Blogs.update_post(partial, %{"title" => "My trip"})
      assert {:ok, %{slug: "a-title"}} = Blogs.update_post(same, %{"title" => "A title"})
    end

    test "an existing slug never changes", ctx do
      post = publish_titled(ctx.blog, ctx.user, "Weekly notes")
      assert {:ok, %{slug: "weekly-notes"}} = Blogs.update_post(post, %{"title" => "花見"})
    end
  end

  describe "update_post/2 (publish)" do
    test "requires title/story" do
      post = insert(:post, status: "draft", title: nil, story: nil)

      assert {:error, changeset} = Blogs.update_post(post, %{"title" => "", "story" => ""})
      assert "can't be blank" in errors_on(changeset).title
      assert "can't be blank" in errors_on(changeset).story
    end

    test "flips a draft's status to published" do
      post = insert(:post, status: "draft", title: nil, story: nil)

      assert {:ok, updated} =
               Blogs.update_post(post, %{"title" => "A title", "story" => "<p>hi</p>"})

      assert updated.status == "published"
      assert updated.publish_at != nil
    end

    test "leaves an already-published post's status and publish_at alone" do
      post = insert(:post, status: "published")
      original_publish_at = post.publish_at

      assert {:ok, updated} = Blogs.update_post(post, %{"title" => "New title"})

      assert updated.status == "published"
      assert updated.publish_at == original_publish_at
    end

    test "casts summary and social_image_url, both optional" do
      post = insert(:post, status: "published")

      assert {:ok, updated} =
               Blogs.update_post(post, %{
                 "summary" => "A manual summary",
                 "social_image_url" => "https://cdn.example.com/card.jpg"
               })

      assert updated.summary == "A manual summary"
      assert updated.social_image_url == "https://cdn.example.com/card.jpg"

      assert {:ok, unset} = Blogs.update_post(updated, %{"title" => "Still fine without them"})
      assert unset.summary == "A manual summary"
      assert unset.social_image_url == "https://cdn.example.com/card.jpg"
    end

    test "leaves existing tags alone when attrs has no tags key" do
      post = insert(:post, status: "published")
      {:ok, post} = Blogs.update_post(post, %{"tags" => "Food"})

      assert {:ok, updated} = Blogs.update_post(post, %{"title" => "New title"})

      assert updated |> Ecto.assoc(:tags) |> Repo.all() |> Enum.map(& &1.name) == ["Food"]
    end

    test "clears tags when attrs explicitly includes a blank tags key" do
      post = insert(:post, status: "published")
      {:ok, post} = Blogs.update_post(post, %{"tags" => "Food"})

      assert {:ok, updated} = Blogs.update_post(post, %{"tags" => ""})

      assert updated |> Ecto.assoc(:tags) |> Repo.all() == []
    end
  end

  describe "unpublish_post/1" do
    test "returns a post to draft, and publishing again keeps its date and address" do
      post = insert(:post, publish_at: ~U[2010-04-27 10:00:00Z], slug: "a-post")

      assert {:ok, draft} = Blogs.unpublish_post(post)
      assert draft.status == "draft"

      assert {:ok, again} = Blogs.update_post(draft, %{"title" => "A new title"})
      assert again.status == "published"
      assert again.publish_at == ~U[2010-04-27 10:00:00Z]
      assert again.slug == "a-post"
    end

    test "can't be done by saving or autosaving" do
      post = insert(:post)
      assert {:ok, %{status: "published"}} = Blogs.autosave_post(post, %{"status" => "draft"})
      assert {:ok, %{status: "published"}} = Blogs.update_post(post, %{"status" => "draft"})
    end
  end

  describe "backfill_social_card_fields/0" do
    test "fills in a blank social_image_url, and leaves summary for the author" do
      post =
        insert(:post,
          story:
            "<p>Hello there, this is the story.</p><img src=\"https://cdn.example.com/a.png\">",
          summary: nil,
          social_image_url: nil
        )

      Blogs.backfill_social_card_fields()

      updated = Blogs.get_post!(post.id)
      assert updated.summary == nil
      assert updated.social_image_url == "https://cdn.example.com/a.png"
    end

    test "never overwrites an existing manual summary or social_image_url" do
      post =
        insert(:post,
          story: "<p>Different content entirely.</p>",
          summary: "A hand-written summary",
          social_image_url: "https://cdn.example.com/manual.jpg"
        )

      Blogs.backfill_social_card_fields()

      updated = Blogs.get_post!(post.id)
      assert updated.summary == "A hand-written summary"
      assert updated.social_image_url == "https://cdn.example.com/manual.jpg"
    end

    test "leaves a field nil when there's nothing to generate it from" do
      post = insert(:post, story: "<p></p>", summary: nil, social_image_url: nil)

      Blogs.backfill_social_card_fields()

      updated = Blogs.get_post!(post.id)
      assert updated.summary == nil
      assert updated.social_image_url == nil
    end

    test "does not change a draft post's status or publish_at" do
      post =
        insert(:post,
          status: "draft",
          publish_at: nil,
          story: "<p>Draft content.</p>",
          summary: nil,
          social_image_url: nil
        )

      Blogs.backfill_social_card_fields()

      updated = Blogs.get_post!(post.id)
      assert updated.status == "draft"
      assert updated.publish_at == nil
    end

    test "is idempotent -- running it twice doesn't change anything the first run set" do
      post =
        insert(:post,
          story: "<p>Stable content.</p><img src=\"https://cdn.example.com/b.png\">",
          summary: nil,
          social_image_url: nil
        )

      Blogs.backfill_social_card_fields()
      first_pass = Blogs.get_post!(post.id)

      Blogs.backfill_social_card_fields()
      second_pass = Blogs.get_post!(post.id)

      assert first_pass.summary == second_pass.summary
      assert first_pass.social_image_url == second_pass.social_image_url
      assert first_pass.updated_at == second_pass.updated_at
    end
  end

  describe "clear_backfilled_summaries/0" do
    test "clears only summaries that are the post's own truncated text" do
      copied = insert(:post, slug: "copied", story: "<p>The story.</p>", summary: "The story.")
      written = insert(:post, slug: "written", story: "<p>The story.</p>", summary: "Mine")

      assert Blogs.clear_backfilled_summaries() == 1
      assert Blogs.get_post!(copied.id).summary == nil
      assert Blogs.get_post!(written.id).summary == "Mine"
    end
  end

  describe "list_draft_posts_for_user/2" do
    test "lists only the given user's drafts for the given blog" do
      blog = insert(:blog)
      user = insert(:user)
      draft = insert(:post, blog: blog, user: user, status: "draft")
      insert(:post, blog: blog, user: user, status: "published")
      insert(:post, blog: blog, user: insert(:user), status: "draft")
      insert(:post, blog: insert(:blog), user: user, status: "draft")

      results = Blogs.list_draft_posts_for_user(blog.id, user.id)

      assert Enum.map(results, & &1.id) == [draft.id]
    end
  end

  describe "only_published/1" do
    test "excludes draft posts from query_posts/0" do
      published = insert(:post, status: "published")
      insert(:post, status: "draft")

      results = Blogs.query_posts() |> Blogs.only_published() |> ExJagaimoBlog.Repo.all()

      assert Enum.map(results, & &1.id) == [published.id]
    end

    test "feed_posts_for_blog/2 excludes drafts" do
      blog = insert(:blog)
      published = insert(:post, blog: blog, status: "published")
      insert(:post, blog: blog, status: "draft")

      results = Blogs.feed_posts_for_blog(blog)

      assert Enum.map(results, & &1.id) == [published.id]
    end

    test "list_latest_posts_for_blog/2 excludes drafts" do
      blog = insert(:blog)
      published = insert(:post, blog: blog, status: "published")
      insert(:post, blog: blog, status: "draft")

      results = Blogs.list_latest_posts_for_blog(blog)

      assert Enum.map(results, & &1.id) == [published.id]
    end
  end
end
