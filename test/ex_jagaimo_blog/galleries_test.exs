defmodule ExJagaimoBlog.GalleriesTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Galleries
  alias ExJagaimoBlog.Galleries.Gallery

  describe "get_or_create_favicon_gallery/1" do
    test "creates a favicon gallery for a blog that doesn't have one yet" do
      blog = insert(:blog)

      assert {:ok, gallery} = Galleries.get_or_create_favicon_gallery(blog.id)
      assert gallery.blog_id == blog.id
      assert gallery.kind == "favicon"
      assert gallery.single_active
    end

    test "reuses the existing favicon gallery on a second call" do
      blog = insert(:blog)

      assert {:ok, first} = Galleries.get_or_create_favicon_gallery(blog.id)
      assert {:ok, second} = Galleries.get_or_create_favicon_gallery(blog.id)
      assert first.id == second.id
    end

    test "different blogs get different favicon galleries" do
      blog_a = insert(:blog)
      blog_b = insert(:blog)

      assert {:ok, gallery_a} = Galleries.get_or_create_favicon_gallery(blog_a.id)
      assert {:ok, gallery_b} = Galleries.get_or_create_favicon_gallery(blog_b.id)
      assert gallery_a.id != gallery_b.id
    end
  end

  describe "get_or_create_hero_gallery/1" do
    test "creates a non-single-active hero gallery" do
      blog = insert(:blog)

      assert {:ok, gallery} = Galleries.get_or_create_hero_gallery(blog.id)
      assert gallery.kind == "hero"
      refute gallery.single_active
    end

    test "reuses the existing hero gallery on a second call" do
      blog = insert(:blog)

      assert {:ok, first} = Galleries.get_or_create_hero_gallery(blog.id)
      assert {:ok, second} = Galleries.get_or_create_hero_gallery(blog.id)
      assert first.id == second.id
    end
  end

  describe "get_or_create_author_bio_gallery/2" do
    test "creates an author_bio gallery scoped to the blog and user" do
      blog = insert(:blog)
      user = insert(:user)

      assert {:ok, gallery} = Galleries.get_or_create_author_bio_gallery(blog.id, user.id)
      assert gallery.blog_id == blog.id
      assert gallery.user_id == user.id
      assert gallery.kind == "author_bio"
      refute gallery.single_active
    end

    test "reuses the existing gallery for the same blog and user" do
      blog = insert(:blog)
      user = insert(:user)

      assert {:ok, first} = Galleries.get_or_create_author_bio_gallery(blog.id, user.id)
      assert {:ok, second} = Galleries.get_or_create_author_bio_gallery(blog.id, user.id)
      assert first.id == second.id
    end

    test "two different authors of the same blog get two different galleries" do
      blog = insert(:blog)
      author_a = insert(:user)
      author_b = insert(:user)

      assert {:ok, gallery_a} = Galleries.get_or_create_author_bio_gallery(blog.id, author_a.id)
      assert {:ok, gallery_b} = Galleries.get_or_create_author_bio_gallery(blog.id, author_b.id)
      assert gallery_a.id != gallery_b.id
    end
  end

  describe "list_galleries_for_blog/1" do
    test "lists only this blog's galleries" do
      blog = insert(:blog)
      other_blog = insert(:blog)

      {:ok, favicon} = Galleries.get_or_create_favicon_gallery(blog.id)
      {:ok, hero} = Galleries.get_or_create_hero_gallery(blog.id)
      {:ok, _other} = Galleries.get_or_create_favicon_gallery(other_blog.id)

      ids = blog.id |> Galleries.list_galleries_for_blog() |> Enum.map(& &1.id) |> Enum.sort()
      assert ids == Enum.sort([favicon.id, hero.id])
    end
  end

  describe "Gallery.changeset/2" do
    test "requires blog_id, kind, name, and slug" do
      changeset = Gallery.changeset(%Gallery{}, %{})
      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).blog_id
      assert "can't be blank" in errors_on(changeset).kind
      assert "can't be blank" in errors_on(changeset).name
      assert "can't be blank" in errors_on(changeset).slug
    end

    test "rejects an unrecognized kind" do
      blog = insert(:blog)

      changeset =
        Gallery.changeset(%Gallery{}, %{
          blog_id: blog.id,
          kind: "wat",
          name: "Wat",
          slug: "wat"
        })

      assert "is invalid" in errors_on(changeset).kind
    end

    test "requires user_id when kind is author_bio" do
      blog = insert(:blog)

      changeset =
        Gallery.changeset(%Gallery{}, %{
          blog_id: blog.id,
          kind: "author_bio",
          name: "Author bio",
          slug: "author-bio-1"
        })

      assert "can't be blank" in errors_on(changeset).user_id
    end

    test "rejects a user_id when kind is not author_bio" do
      blog = insert(:blog)
      user = insert(:user)

      changeset =
        Gallery.changeset(%Gallery{}, %{
          blog_id: blog.id,
          user_id: user.id,
          kind: "favicon",
          name: "Favicon",
          slug: "favicon"
        })

      refute changeset.valid?
      assert errors_on(changeset).user_id
    end

    test "enforces a unique slug per blog" do
      blog = insert(:blog)
      {:ok, _first} = Galleries.get_or_create_favicon_gallery(blog.id)

      assert {:error, changeset} =
               %Gallery{}
               |> Gallery.changeset(%{
                 blog_id: blog.id,
                 kind: "custom",
                 name: "Also favicon-slugged",
                 slug: "favicon"
               })
               |> Repo.insert()

      assert "has already been taken" in errors_on(changeset).slug
    end
  end
end
