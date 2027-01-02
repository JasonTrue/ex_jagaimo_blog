defmodule ExJagaimoBlogWeb.RelatedPostsList do
  @moduledoc """
  Links to related posts, with their dates.
  """
  use Phoenix.Component

  import ExJagaimoBlogWeb.CommonViewHelpers, only: [permalink_path: 2, published_time: 2]

  attr :posts, :list, required: true

  def related_posts_list(assigns) do
    ~H"""
    <ul class="space-y-2">
      <li :for={post <- @posts}>
        <.link href={permalink_path(nil, post)} class="group block pointer-coarse:py-1">
          <span class="group-hover:underline">{post.title}</span>
          <span class="block text-sm text-base-content/70">
            {published_time(post, "{Mfull} {D}, {YYYY}")}
          </span>
        </.link>
      </li>
    </ul>
    """
  end
end
