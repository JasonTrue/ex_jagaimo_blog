defmodule ExJagaimoBlogWeb.Layouts do
  use ExJagaimoBlogWeb, :html

  embed_templates "layout_html/*"

  # The top bar's menus are popovers, so the browser closes them on Escape or a
  # click elsewhere, without any script.
  attr :menu, :string, required: true
  attr :icon, :string, required: true
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block

  defp top_bar_button(assigns) do
    ~H"""
    <button
      type="button"
      popovertarget={@menu}
      class={["btn btn-sm btn-ghost pointer-coarse:h-11 pointer-coarse:min-w-11 hover:bg-white/15 hover:text-white active:bg-white/15", @inner_block == [] && "btn-square", @class]}
      {@rest}
    >
      <span class={[@icon, "size-5"]} aria-hidden="true"></span>
      {render_slot(@inner_block)}
    </button>
    """
  end

  attr :id, :string, required: true
  attr :class, :string, required: true
  slot :inner_block, required: true

  defp top_bar_menu(assigns) do
    ~H"""
    <div
      id={@id}
      popover
      class={[
        "absolute top-12 pointer-coarse:top-16 bottom-auto w-60 p-2 rounded-box bg-base-100 text-base-content",
        "border border-base-300 shadow-lg",
        @class
      ]}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end

  attr :href, :string, required: true
  attr :icon, :string, required: true
  attr :method, :string, default: "get"
  slot :inner_block, required: true

  defp top_bar_link(assigns) do
    ~H"""
    <.link
      href={@href}
      method={@method}
      class="flex items-center gap-3 px-3 py-2 pointer-coarse:min-h-11 rounded-field hover:bg-base-200"
    >
      <span class={[@icon, "size-5 shrink-0"]} aria-hidden="true"></span>
      <span class="min-w-0">{render_slot(@inner_block)}</span>
    </.link>
    """
  end
end
