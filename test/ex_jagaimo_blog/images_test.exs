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
end
