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
end
