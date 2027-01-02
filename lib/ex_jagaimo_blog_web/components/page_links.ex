defmodule ExJagaimoBlogWeb.PageLinks do
  @moduledoc """
  Links to a blog's published pages, for its header.
  """
  use ExJagaimoBlogWeb, :html

  alias ExJagaimoBlog.Pages

  attr :blog, :map, required: true
  attr :class, :string, default: nil

  def page_links(assigns) do
    assigns = assign(assigns, :pages, Pages.list_published_pages(assigns.blog))

    ~H"""
    <nav
      :if={@pages != []}
      aria-label={gettext("Pages")}
      class={["flex flex-wrap gap-x-4 gap-y-1 pt-2", @class]}
    >
      <.link
        :for={page <- @pages}
        href={~p"/pages/#{page}"}
        class="underline wrap-anywhere pointer-coarse:py-2.5"
      >
        {page.title}
      </.link>
    </nav>
    """
  end
end
