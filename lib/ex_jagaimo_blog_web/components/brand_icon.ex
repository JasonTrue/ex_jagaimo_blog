defmodule ExJagaimoBlogWeb.BrandIcon do
  @moduledoc """
  Icons of social media and other services, from `brand_icons/`.

  Most are from Font Awesome Free (CC BY 4.0, credited in each file and in the
  README).
  """
  use Phoenix.Component

  import ExJagaimoBlogWeb.CoreComponents, only: [icon: 1]

  @paths Path.wildcard(Path.join([__DIR__, "brand_icons", "*.svg"]))
  for path <- @paths, do: @external_resource(path)

  @icons Map.new(@paths, fn path ->
           svg = File.read!(path)
           [_, view_box] = Regex.run(~r/viewBox="([^"]+)"/, svg)
           [_, shape] = Regex.run(~r/<path d="([^"]+)"/, svg)
           {Path.basename(path, ".svg"), {view_box, shape}}
         end)

  attr :service, :atom, required: true
  attr :fallback, :string, default: "hero-globe-alt", doc: "for a service with no icon"
  attr :class, :string, default: "size-4"

  def brand_icon(assigns) do
    case @icons[to_string(assigns.service)] do
      nil ->
        ~H"""
        <.icon name={@fallback} class={@class} />
        """

      {view_box, shape} ->
        assigns = assign(assigns, view_box: view_box, shape: shape)

        ~H"""
        <svg viewBox={@view_box} class={@class} fill="currentColor" aria-hidden="true">
          <path d={@shape} />
        </svg>
        """
    end
  end
end
