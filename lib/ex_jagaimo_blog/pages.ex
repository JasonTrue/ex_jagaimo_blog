defmodule ExJagaimoBlog.Pages do
  @moduledoc """
  A blog's standalone pages, such as "About" or "Contact".
  """
  import Ecto.Query

  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlog.Pages.Page
  alias ExJagaimoBlog.Repo

  @doc "All of a blog's pages, including unpublished ones, by title."
  def list_pages(%Blog{} = blog), do: blog |> by_title() |> Repo.all()

  @doc "The pages readers can see, by title."
  def list_published_pages(%Blog{} = blog),
    do: blog |> by_title() |> where([page], page.published) |> Repo.all()

  defp by_title(%Blog{id: blog_id}) do
    from page in Page, where: page.blog_id == ^blog_id, order_by: [page.title, page.id]
  end

  def get_page!(%Blog{id: blog_id}, slug), do: Repo.get_by!(Page, blog_id: blog_id, slug: slug)

  def get_published_page!(%Blog{id: blog_id}, slug),
    do: Repo.get_by!(Page, blog_id: blog_id, slug: slug, published: true)

  @doc "The blog's published page at /pages/about, or `nil`. It also describes the blog on social cards."
  def get_about_page(%Blog{id: blog_id}),
    do: Repo.get_by(Page, blog_id: blog_id, slug: "about", published: true)

  def create_page(%Blog{id: blog_id}, attrs),
    do: %Page{blog_id: blog_id} |> Page.changeset(attrs) |> Repo.insert()

  def update_page(%Page{} = page, attrs), do: page |> Page.changeset(attrs) |> Repo.update()

  def delete_page(%Page{} = page), do: Repo.delete(page)

  def change_page(%Page{} = page, attrs \\ %{}), do: Page.changeset(page, attrs)
end
