defmodule ExJagaimoBlog.PagesTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Pages

  setup do: %{blog: insert(:blog)}

  defp new_page(blog, attrs),
    do: Pages.create_page(blog, Map.merge(%{"title" => "About me", "body" => "<p>Hi</p>"}, attrs))

  test "a page's address comes from its title unless one is given", %{blog: blog} do
    assert {:ok, %{slug: "about-me", published: false}} = new_page(blog, %{})
    assert {:ok, %{slug: "about"}} = new_page(blog, %{"slug" => " About "})
  end

  test "changing the title later leaves the address alone", %{blog: blog} do
    {:ok, page} = new_page(blog, %{})
    assert {:ok, %{slug: "about-me"}} = Pages.update_page(page, %{"title" => "Who I am"})
  end

  test "a title with nothing to build an address from asks for one", %{blog: blog} do
    assert {:error, changeset} = new_page(blog, %{"title" => "自己紹介"})
    assert %{slug: [message]} = errors_on(changeset)
    assert message =~ "enter an address"
    assert {:ok, %{slug: "about"}} = new_page(blog, %{"title" => "自己紹介", "slug" => "about"})
  end

  test "addresses are checked, and unique on a blog", %{blog: blog} do
    for slug <- ["new", "a/b", "a b", "あ", "-a", "a--b"] do
      assert {:error, changeset} = new_page(blog, %{"slug" => slug})
      assert %{slug: [_ | _]} = errors_on(changeset)
    end

    assert {:ok, _} = new_page(blog, %{"slug" => "about"})
    assert {:error, changeset} = new_page(blog, %{"slug" => "about"})
    assert %{slug: ["is already used by another page"]} = errors_on(changeset)
    assert {:ok, _} = new_page(insert(:blog), %{"slug" => "about"})
  end

  test "a page can't be moved to another blog by what's submitted", %{blog: blog} do
    other = insert(:blog)
    assert {:ok, page} = new_page(blog, %{"blog_id" => other.id})
    assert {:ok, page} = Pages.update_page(page, %{"blog_id" => other.id})
    assert page.blog_id == blog.id
  end

  test "only a blog's own published pages are listed for readers, by title", %{blog: blog} do
    for title <- ["Contact", "About"], do: insert(:page, blog: blog, title: title)
    insert(:page, blog: blog, title: "Unfinished", published: false)
    insert(:page, title: "Elsewhere")

    assert ["About", "Contact"] = blog |> Pages.list_published_pages() |> Enum.map(& &1.title)

    assert ["About", "Contact", "Unfinished"] =
             blog |> Pages.list_pages() |> Enum.map(& &1.title)
  end

  test "deleting a blog deletes its pages", %{blog: blog} do
    page = insert(:page, blog: blog)
    {:ok, _} = Blogs.delete_blog(blog)
    refute Repo.reload(page)
  end
end
