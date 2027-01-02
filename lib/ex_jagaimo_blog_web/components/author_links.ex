defmodule ExJagaimoBlogWeb.AuthorLinks do
  @moduledoc """
  An author's social media and website links.

  The icons are in `brand_icons/`. Most are from Font Awesome Free (CC BY 4.0,
  credited in each file and in the README).
  """
  use Phoenix.Component

  import ExJagaimoBlogWeb.CoreComponents, only: [icon: 1]

  alias ExJagaimoBlog.Accounts.Link

  @icons Map.new(Link.services(), fn service ->
           path = Path.join([__DIR__, "brand_icons", "#{service}.svg"])
           @external_resource path
           svg = File.read!(path)
           [_, view_box] = Regex.run(~r/viewBox="([^"]+)"/, svg)
           [_, shape] = Regex.run(~r/<path d="([^"]+)"/, svg)
           {service, {view_box, shape}}
         end)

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
        <.service_icon service={Link.service(link)} />
        <span :if={!@icons_only}>{Link.name(link)}</span>
      </a>
    </span>
    """
  end

  attr :service, :atom, required: true

  defp service_icon(%{service: nil} = assigns) do
    ~H"""
    <.icon name="hero-globe-alt" class="size-4" />
    """
  end

  defp service_icon(assigns) do
    {view_box, shape} = Map.fetch!(@icons, assigns.service)
    assigns = assign(assigns, view_box: view_box, shape: shape)

    ~H"""
    <svg viewBox={@view_box} class="size-4" fill="currentColor" aria-hidden="true">
      <path d={@shape} />
    </svg>
    """
  end
end
