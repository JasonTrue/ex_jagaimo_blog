defmodule ExJagaimoBlogWeb.RelatedPostsLive do
  @moduledoc """
  A "Related posts..." link for a post in a list, which fetches and shows them
  when it's clicked. Until the page has connected, it's an ordinary link to the
  list on the post's own page.

  Expects a session with the post's `"post_id"` and its `"path"`.
  """
  use ExJagaimoBlogWeb, :live_view

  import ExJagaimoBlogWeb.RelatedPostsList

  alias ExJagaimoBlog.RelatedPosts

  def mount(_params, %{"post_id" => post_id, "path" => path}, socket) do
    {:ok, assign(socket, post_id: post_id, path: path, posts: nil), layout: false}
  end

  def handle_event("toggle", _params, %{assigns: %{posts: nil}} = socket),
    do: {:noreply, assign(socket, posts: RelatedPosts.list(socket.assigns.post_id))}

  def handle_event("toggle", _params, socket), do: {:noreply, assign(socket, posts: nil)}

  def render(assigns) do
    ~H"""
    <.link :if={!connected?(@socket)} href={@path <> "#related-posts"} class={link_class()}>
      {gettext("Related posts...")}
    </.link>
    <button
      :if={connected?(@socket)}
      type="button"
      phx-click="toggle"
      aria-expanded={to_string(@posts != nil)}
      class={link_class()}
    >
      {gettext("Related posts...")}
    </button>
    <div :if={@posts} class="pt-2">
      <.related_posts_list posts={@posts} />
      <p :if={@posts == []} class="text-sm text-base-content/70">
        {gettext("No related posts any more.")}
      </p>
    </div>
    """
  end

  defp link_class, do: "inline-block underline text-sm cursor-pointer pointer-coarse:py-3"
end
