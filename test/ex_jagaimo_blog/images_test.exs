defmodule ExJagaimoBlog.ImagesTest do
  use ExJagaimoBlog.DataCase, async: true

  import Ecto.Query

  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.Image
  alias ExJagaimoBlog.Repo

  describe "path_for/4" do
    test "uses the given slug when present" do
      assert Images.path_for(1, 2, "gallery", "summer-trip") ==
               "uploads/1/2/gallery/summer-trip"
    end

    test "uses the given uuid when no slug is available" do
      assert Images.path_for(1, 2, "favicon", "a1b2c3") == "uploads/1/2/favicon/a1b2c3"
    end
  end

  describe "create_image/1" do
    test "computes s3_key from the given slug" do
      user = insert(:user)
      blog = insert(:blog)

      assert {:ok, image} =
               Images.create_image(%{
                 user_id: user.id,
                 blog_id: blog.id,
                 type: "gallery",
                 slug: "summer-trip"
               })

      assert image.s3_key == "uploads/#{user.id}/#{blog.id}/gallery/summer-trip"
      assert image.uuid
    end

    test "falls back to a generated uuid for s3_key when no slug is given" do
      user = insert(:user)
      blog = insert(:blog)

      assert {:ok, image} =
               Images.create_image(%{
                 user_id: user.id,
                 blog_id: blog.id,
                 type: "favicon"
               })

      assert image.uuid
      assert image.s3_key == "uploads/#{user.id}/#{blog.id}/favicon/#{image.uuid}"
    end

    test "reuses a pre-generated uuid/s3_key instead of generating new ones" do
      user = insert(:user)
      blog = insert(:blog)
      uuid = Ecto.UUID.generate()
      key = Images.path_for(user.id, blog.id, "favicon", uuid)

      assert {:ok, image} =
               Images.create_image(%{
                 user_id: user.id,
                 blog_id: blog.id,
                 type: "favicon",
                 uuid: uuid,
                 s3_key: key
               })

      assert image.uuid == uuid
      assert image.s3_key == key
    end

    test "requires user_id, blog_id, and type" do
      assert {:error, changeset} = Images.create_image(%{})

      assert "can't be blank" in errors_on(changeset).user_id
      assert "can't be blank" in errors_on(changeset).blog_id
      assert "can't be blank" in errors_on(changeset).type
    end

    test "rejects an unrecognized type" do
      user = insert(:user)
      blog = insert(:blog)

      assert {:error, changeset} =
               Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "wat"})

      assert "is invalid" in errors_on(changeset).type
    end

    test "accepts an associated post_id for post_embed images" do
      user = insert(:user)
      post = insert(:post)

      assert {:ok, image} =
               Images.create_image(%{
                 user_id: user.id,
                 blog_id: post.blog_id,
                 post_id: post.id,
                 type: "post_embed"
               })

      assert image.post_id == post.id
    end

    test "returns an error changeset instead of raising for a nonexistent post_id" do
      user = insert(:user)
      blog = insert(:blog)

      assert {:error, changeset} =
               Images.create_image(%{
                 user_id: user.id,
                 blog_id: blog.id,
                 post_id: -1,
                 type: "post_embed"
               })

      assert "does not exist" in errors_on(changeset).post_id
    end

    test "returns an error changeset instead of raising for a nonexistent blog_id" do
      user = insert(:user)

      assert {:error, changeset} =
               Images.create_image(%{user_id: user.id, blog_id: -1, type: "favicon"})

      assert "does not exist" in errors_on(changeset).blog_id
    end
  end

  describe "update_image/2" do
    test "updates alt_text on an existing image" do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, image} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      assert {:ok, updated} = Images.update_image(image, %{alt_text: "a new description"})
      assert updated.alt_text == "a new description"
      assert updated.s3_key == image.s3_key
      assert updated.uuid == image.uuid
    end

    test "returns an error changeset for an invalid update" do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, image} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      assert {:error, changeset} = Images.update_image(image, %{type: "wat"})
      assert "is invalid" in errors_on(changeset).type
    end
  end

  describe "list_images_for/2" do
    test "lists images for a blog filtered by type" do
      blog = insert(:blog)
      other_blog = insert(:blog)
      user = insert(:user)

      {:ok, favicon} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, _hero} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "hero"})

      {:ok, _other_blog_favicon} =
        Images.create_image(%{user_id: user.id, blog_id: other_blog.id, type: "favicon"})

      assert [%Image{id: id}] = Images.list_images_for(blog.id, type: "favicon")
      assert id == favicon.id
    end

    test "lists images for a post" do
      user = insert(:user)
      post = insert(:post)
      other_post = insert(:post, blog: post.blog)

      {:ok, embedded} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: post.blog_id,
          post_id: post.id,
          type: "post_embed"
        })

      {:ok, _other} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: other_post.blog_id,
          post_id: other_post.id,
          type: "post_embed"
        })

      assert [%Image{id: id}] = Images.list_images_for(post.blog_id, post_id: post.id)
      assert id == embedded.id
    end

    test "lists images for a not-yet-saved post, scoped by draft_token" do
      user = insert(:user)
      blog = insert(:blog)
      draft_token = Ecto.UUID.generate()
      other_draft_token = Ecto.UUID.generate()

      {:ok, drafted} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          draft_token: draft_token,
          type: "post_embed"
        })

      {:ok, _other_draft} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          draft_token: other_draft_token,
          type: "post_embed"
        })

      assert [%Image{id: id}] =
               Images.list_images_for(blog.id, draft_token: draft_token)

      assert id == drafted.id
    end
  end

  describe "create_image/1 auto-activation" do
    test "activates the first image of a blog/type automatically" do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, image} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      assert image.active
    end

    test "does not activate a second image of a blog/type that already has one active" do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, _first} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, second} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          uuid: Ecto.UUID.generate()
        })

      refute second.active
    end
  end

  describe "active_images_for/2" do
    test "returns only the active images for a blog/type" do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, active} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, _inactive} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          uuid: Ecto.UUID.generate()
        })

      assert [%Image{id: id}] = Images.active_images_for(blog.id, "favicon")
      assert id == active.id
    end

    test "returns an empty list when nothing is active" do
      blog = insert(:blog)
      assert Images.active_images_for(blog.id, "favicon") == []
    end
  end

  describe "create_image/1 gallery resolution" do
    test "stamps a favicon image with the blog's favicon gallery" do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, image} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      assert {:ok, gallery} = ExJagaimoBlog.Galleries.get_or_create_favicon_gallery(blog.id)
      assert image.gallery_id == gallery.id
    end

    test "stamps a hero image with the blog's hero gallery" do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, image} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "hero"})

      assert {:ok, gallery} = ExJagaimoBlog.Galleries.get_or_create_hero_gallery(blog.id)
      assert image.gallery_id == gallery.id
    end

    test "stamps an author_bio image with that author's own gallery, not a blog-wide one" do
      blog = insert(:blog)
      author_a = insert(:user)
      author_b = insert(:user)

      {:ok, image_a} =
        Images.create_image(%{user_id: author_a.id, blog_id: blog.id, type: "author_bio"})

      {:ok, image_b} =
        Images.create_image(%{user_id: author_b.id, blog_id: blog.id, type: "author_bio"})

      assert image_a.gallery_id != image_b.gallery_id
    end

    test "leaves gallery_id nil for post_embed images" do
      user = insert(:user)
      post = insert(:post)

      {:ok, image} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: post.blog_id,
          post_id: post.id,
          type: "post_embed"
        })

      assert image.gallery_id == nil
    end
  end

  describe "list_images_for_gallery/1 and active_images_for_gallery/1" do
    test "scopes strictly to the given gallery, not just blog+type" do
      blog = insert(:blog)
      author_a = insert(:user)
      author_b = insert(:user)

      {:ok, image_a} =
        Images.create_image(%{user_id: author_a.id, blog_id: blog.id, type: "author_bio"})

      {:ok, _image_b} =
        Images.create_image(%{user_id: author_b.id, blog_id: blog.id, type: "author_bio"})

      assert [%Image{id: id}] = Images.list_images_for_gallery(image_a.gallery_id)
      assert id == image_a.id
      assert [%Image{id: id}] = Images.active_images_for_gallery(image_a.gallery_id)
      assert id == image_a.id
    end
  end

  describe "activate_image/1" do
    test "generalizes on the gallery's single_active flag, not a hardcoded favicon type" do
      blog = insert(:blog)

      {:ok, gallery} =
        %ExJagaimoBlog.Galleries.Gallery{}
        |> ExJagaimoBlog.Galleries.Gallery.changeset(%{
          blog_id: blog.id,
          kind: "custom",
          name: "Logo variants",
          slug: "logo-variants",
          single_active: true
        })
        |> Repo.insert()

      {:ok, first} =
        %Image{}
        |> Image.changeset(%{
          user_id: insert(:user).id,
          blog_id: blog.id,
          type: "gallery",
          gallery_id: gallery.id,
          slug: "one"
        })
        |> Repo.insert()

      {:ok, second} =
        %Image{}
        |> Image.changeset(%{
          user_id: insert(:user).id,
          blog_id: blog.id,
          type: "gallery",
          gallery_id: gallery.id,
          slug: "two"
        })
        |> Repo.insert()

      {:ok, _first} = Images.activate_image(first)
      assert {:ok, _second} = Images.activate_image(second)

      assert [%Image{id: id}] = Images.active_images_for_gallery(gallery.id)
      assert id == second.id
    end

    test "deactivates a previously active favicon when activating a different one" do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, first} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, second} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          uuid: Ecto.UUID.generate()
        })

      assert {:ok, second} = Images.activate_image(second)
      assert second.active

      assert [%Image{id: id}] = Images.active_images_for(blog.id, "favicon")
      assert id == second.id
      refute Repo.get!(Image, first.id).active
    end

    test "activating a hero image does not deactivate sibling heroes" do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, first} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "hero"})

      {:ok, second} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "hero",
          uuid: Ecto.UUID.generate()
        })

      assert {:ok, _second} = Images.activate_image(second)

      ids = blog.id |> Images.active_images_for("hero") |> Enum.map(& &1.id) |> Enum.sort()
      assert ids == Enum.sort([first.id, second.id])
    end
  end

  describe "deactivate_image/1" do
    test "deactivates an active image" do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, image} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      assert image.active
      assert {:ok, deactivated} = Images.deactivate_image(image)
      refute deactivated.active
      assert Images.active_images_for(blog.id, "favicon") == []
    end
  end

  describe "delete_image/2" do
    test "deletes the S3 object then the DB row on success" do
      user = insert(:user)
      blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")

      {:ok, image} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      fake_request = fn _operation, _config_overrides ->
        {:ok,
         %{
           body: %{
             access_key_id: "ASIAFAKE",
             secret_access_key: "fakesecret",
             session_token: "faketoken",
             expiration: "2026-01-01T00:00:00Z"
           }
         }}
      end

      assert {:ok, _deleted} = Images.delete_image(image, fake_request)
      refute Repo.get(Image, image.id)
    end

    test "leaves the DB row intact when the S3 delete fails" do
      user = insert(:user)
      blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")

      {:ok, image} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      failing_request = fn _operation, _config_overrides ->
        {:error, {:http_error, 403, "denied"}}
      end

      assert {:error, _reason} = Images.delete_image(image, failing_request)
      assert Repo.get(Image, image.id)
    end
  end

  describe "latest_image_for/2" do
    test "returns the most recently created image for a blog/type" do
      blog = insert(:blog)
      user = insert(:user)

      {:ok, older} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, newer} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          uuid: Ecto.UUID.generate()
        })

      Repo.update_all(from(i in Image, where: i.id == ^older.id),
        set: [inserted_at: DateTime.add(DateTime.utc_now(), -60, :second)]
      )

      assert %Image{id: id} = Images.latest_image_for(blog.id, "favicon")
      assert id == newer.id
    end

    test "returns nil when there's no image yet" do
      blog = insert(:blog)
      assert Images.latest_image_for(blog.id, "favicon") == nil
    end
  end

  describe "public_url/2" do
    test "substitutes {key} into the blog's image_cdn_url_pattern when one is set" do
      blog = insert(:blog, image_cdn_url_pattern: "https://cdn.example.com/{key}")
      image = %Image{s3_key: "uploads/1/2/favicon/abc"}

      assert Images.public_url(image, blog) == "https://cdn.example.com/uploads/1/2/favicon/abc"
    end

    test "falls back to a plain S3 url when no pattern is configured" do
      blog =
        insert(:blog,
          image_cdn_url_pattern: nil,
          s3_bucket_name: "my-bucket",
          s3_region: "ap-northeast-1"
        )

      image = %Image{s3_key: "uploads/1/2/favicon/abc"}

      assert Images.public_url(image, blog) ==
               "https://my-bucket.s3.ap-northeast-1.amazonaws.com/uploads/1/2/favicon/abc"
    end

    test "falls back to a plain S3 url when the pattern has no {key} placeholder" do
      # A pattern without {key} (e.g. someone pasted in a bare bucket
      # hostname) can never produce a valid per-image url, and a schemeless
      # string like that renders as a broken same-origin-relative <img src>
      # -- treat it the same as "not configured" rather than using it as-is.
      blog =
        insert(:blog,
          image_cdn_url_pattern: "my-bucket.s3.ap-northeast-1.amazonaws.com",
          s3_bucket_name: "my-bucket",
          s3_region: "ap-northeast-1"
        )

      image = %Image{s3_key: "uploads/1/2/favicon/abc"}

      assert Images.public_url(image, blog) ==
               "https://my-bucket.s3.ap-northeast-1.amazonaws.com/uploads/1/2/favicon/abc"
    end
  end

  describe "enqueue_removed_post_embeds/3" do
    test "enqueues deletion of a post's embedded images no longer referenced in its story" do
      user = insert(:user)
      blog = insert(:blog)
      post = insert(:post, blog: blog, user: user)

      {:ok, kept} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          post_id: post.id
        })

      {:ok, removed} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          post_id: post.id
        })

      story = "<p>hello</p><img src=\"#{Images.public_url(kept, blog)}\">"

      Images.enqueue_removed_post_embeds(blog, story, post_id: post.id)

      assert_enqueued(worker: Images.DeleteImageWorker, args: %{image_id: removed.id})
      refute_enqueued(worker: Images.DeleteImageWorker, args: %{image_id: kept.id})
    end

    test "scopes by draft_token instead, for a not-yet-saved post" do
      user = insert(:user)
      blog = insert(:blog)
      draft_token = Ecto.UUID.generate()

      {:ok, kept} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          draft_token: draft_token
        })

      {:ok, removed} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          draft_token: draft_token
        })

      story = "<img src=\"#{Images.public_url(kept, blog)}\">"

      Images.enqueue_removed_post_embeds(blog, story, draft_token: draft_token)

      assert_enqueued(worker: Images.DeleteImageWorker, args: %{image_id: removed.id})
      refute_enqueued(worker: Images.DeleteImageWorker, args: %{image_id: kept.id})
    end

    test "enqueues nothing when every embedded image is still referenced" do
      user = insert(:user)
      blog = insert(:blog)
      post = insert(:post, blog: blog, user: user)

      {:ok, image} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          post_id: post.id
        })

      story = "<img src=\"#{Images.public_url(image, blog)}\">"

      Images.enqueue_removed_post_embeds(blog, story, post_id: post.id)

      refute_enqueued(worker: Images.DeleteImageWorker)
    end
  end

  describe "reassign_draft_post_embeds/2" do
    test "sets post_id and clears draft_token on every post_embed image under that draft_token" do
      user = insert(:user)
      blog = insert(:blog)
      post = insert(:post, blog: blog, user: user)
      draft_token = Ecto.UUID.generate()

      {:ok, first} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          draft_token: draft_token
        })

      {:ok, second} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          draft_token: draft_token
        })

      Images.reassign_draft_post_embeds(post, draft_token)

      assert %{post_id: post_id, draft_token: nil} = Repo.get!(Image, first.id)
      assert post_id == post.id
      assert %{post_id: post_id, draft_token: nil} = Repo.get!(Image, second.id)
      assert post_id == post.id
    end

    test "leaves images under a different draft_token untouched" do
      user = insert(:user)
      blog = insert(:blog)
      post = insert(:post, blog: blog, user: user)
      draft_token = Ecto.UUID.generate()
      other_token = Ecto.UUID.generate()

      {:ok, other} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "post_embed",
          draft_token: other_token
        })

      Images.reassign_draft_post_embeds(post, draft_token)

      assert %{post_id: nil, draft_token: ^other_token} = Repo.get!(Image, other.id)
    end

    test "leaves images of a different type under the same draft_token untouched" do
      user = insert(:user)
      blog = insert(:blog)
      post = insert(:post, blog: blog, user: user)
      draft_token = Ecto.UUID.generate()

      {:ok, favicon} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          draft_token: draft_token
        })

      Images.reassign_draft_post_embeds(post, draft_token)

      assert %{post_id: nil, draft_token: ^draft_token} = Repo.get!(Image, favicon.id)
    end
  end
end
