defmodule ExJagaimoBlog.ImagesTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.Image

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
end
