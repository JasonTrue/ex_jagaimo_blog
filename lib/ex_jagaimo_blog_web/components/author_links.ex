defmodule ExJagaimoBlogWeb.AuthorLinks do
  @moduledoc """
  An author's social media and website links.
  """
  use Phoenix.Component

  import ExJagaimoBlogWeb.BrandIcon

  alias ExJagaimoBlog.Accounts.Link

  attr :user, :map, required: true
  attr :icons_only, :boolean, default: false, doc: "for use beside the author's name"

  # rel="me" lets Mastodon show this site as a verified link on the author's
  # profile there.
  def author_links(assigns) do
    ~H"""
    <span
      :if={@user.links != []}
      data-author-links
      class={["inline-flex flex-wrap items-center", if(@icons_only, do: "gap-2 ml-1 align-middle", else: "gap-x-5 gap-y-2")]}
    >
      <a
        :for={link <- @user.links}
        href={link.url}
        rel="me"
        title={@icons_only && Link.name(link)}
        aria-label={@icons_only && Link.name(link)}
        class="inline-flex items-center gap-1.5 hover:underline"
      >
        <.brand_icon service={Link.service(link)} />
        <span :if={!@icons_only}>{Link.name(link)}</span>
      </a>
    </span>
    """
  end
end
