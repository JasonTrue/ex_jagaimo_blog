[migration] = Path.wildcard("priv/repo/migrations/*_copy_blog_descriptions_to_about_pages.exs")

# Already loaded when the test database was migrated just now.
unless Code.ensure_loaded?(ExJagaimoBlog.Repo.Migrations.CopyBlogDescriptionsToAboutPages) do
  Code.require_file(migration)
end

defmodule ExJagaimoBlog.CopyBlogDescriptionsTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Pages
  alias ExJagaimoBlog.Repo.Migrations.CopyBlogDescriptionsToAboutPages

  defp blog_with_description(description) do
    blog = insert(:blog)
    Repo.query!("UPDATE blogs SET description = $1 WHERE id = $2", [description, blog.id])
    blog
  end

  defp copy, do: Repo.query!(CopyBlogDescriptionsToAboutPages.copy_sql())

  test "a description becomes a published About page" do
    blog = blog_with_description("<p>A blog about <strong>soup</strong>.</p>")
    copy()

    assert [page] = Pages.list_pages(blog)
    assert %{title: "About", slug: "about", published: true} = page
    assert page.body == "<p>A blog about <strong>soup</strong>.</p>"
    assert %DateTime{} = page.inserted_at
  end

  test "a blank description doesn't make a page, but one with only an image does" do
    blank = for text <- [nil, "", "  ", "<p></p>", "<p> </p>\n"], do: blog_with_description(text)
    image = blog_with_description(~s(<p><img src="/soup.jpg"></p>))
    copy()

    for blog <- blank, do: assert(Pages.list_pages(blog) == [])
    assert [%{slug: "about"}] = Pages.list_pages(image)
  end

  test "an About page that's already there is left alone" do
    blog = blog_with_description("<p>Old.</p>")
    insert(:page, blog: blog, slug: "about", body: "<p>New.</p>", published: false)
    copy()
    copy()

    assert [%{body: "<p>New.</p>", published: false}] = Pages.list_pages(blog)
  end
end
