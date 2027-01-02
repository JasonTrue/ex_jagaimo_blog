defmodule ExJagaimoBlogWeb.ShareDialog do
  @moduledoc """
  A Share button that opens links to share a post on other services.

  They're ordinary links, so no service's script runs on the blog and nothing
  is sent to one until the reader chooses it.
  """
  use Phoenix.Component
  use Gettext, backend: ExJagaimoBlogWeb.Gettext

  import ExJagaimoBlogWeb.BrandIcon
  import ExJagaimoBlogWeb.CoreComponents, only: [icon: 1]

  attr :id, :string, required: true
  attr :url, :string, required: true
  attr :title, :string, required: true

  def share_dialog(assigns) do
    ~H"""
    <button type="button" popovertarget={@id} class="btn btn-sm">
      <.icon name="hero-arrow-up-on-square" class="size-4" /> {gettext("Share")}
    </button>
    <div
      id={@id}
      popover
      role="dialog"
      aria-labelledby={"#{@id}-title"}
      class="fixed inset-0 m-auto h-fit max-h-[90vh] overflow-y-auto w-[calc(100%-2rem)] max-w-sm p-4 rounded-box bg-base-100 text-base-content border border-base-300 shadow-xl backdrop:bg-black/40"
    >
      <div class="flex items-center justify-between pb-3">
        <h2 id={"#{@id}-title"} class="text-lg font-bold">{gettext("Share this post")}</h2>
        <button
          type="button"
          popovertarget={@id}
          popovertargetaction="hide"
          aria-label={gettext("Close")}
          class="btn btn-sm btn-ghost btn-square"
        >
          <.icon name="hero-x-mark" class="size-5" />
        </button>
      </div>
      <p class="px-3 pb-2 text-sm text-base-content/70 line-clamp-2">{@title}</p>
      <ul class="grid grid-cols-2 gap-1">
        <li :for={{service, name, href} <- services(@url, @title)}>
          <a href={href} target="_blank" rel="noopener nofollow" class={item_class()}>
            <.brand_icon service={service} class="size-5 shrink-0" />
            {name}
          </a>
        </li>
        <li>
          <a href={mailto(@url, @title)} class={item_class()}>
            <.icon name="hero-envelope" class="size-5 shrink-0" /> {gettext("Email")}
          </a>
        </li>
      </ul>
      <button
        type="button"
        hidden
        data-copy={@url}
        data-copied={gettext("Copied to clipboard")}
        class={[item_class(), "w-full mt-2 border border-base-300"]}
      >
        <.icon name="hero-clipboard" class="size-5 shrink-0" />
        <span data-copy-label aria-live="polite">{gettext("Other (copy the link)")}</span>
      </button>
    </div>
    """
  end

  defp item_class,
    do: "flex items-center gap-3 px-3 py-2 rounded-field cursor-pointer hover:bg-base-200"

  # Services with no field for a link take it as part of the text.
  defp services(url, title) do
    text = "#{title} #{url}"

    [
      {:facebook, "Facebook", "https://www.facebook.com/sharer/sharer.php?" <> query(u: url)},
      {:x, "X", "https://x.com/intent/post?" <> query(text: title, url: url)},
      {:bluesky, "Bluesky", "https://bsky.app/intent/compose?" <> query(text: text)},
      {:threads, "Threads",
       "https://www.threads.com/intent/post?" <> query(text: title, url: url)},
      {:mastodon, "Mastodon", "https://share.joinmastodon.org/#" <> query(text: text)},
      {:linkedin, "LinkedIn",
       "https://www.linkedin.com/sharing/share-offsite/?" <> query(url: url)},
      {:reddit, "Reddit", "https://www.reddit.com/submit?" <> query(url: url, title: title)},
      {:whatsapp, "WhatsApp", "https://wa.me/?" <> query(text: text)},
      {:line, "LINE", "https://social-plugins.line.me/lineit/share?" <> query(url: url)}
    ]
  end

  defp mailto(url, title), do: "mailto:?" <> query(subject: title, body: url)

  # Spaces as %20: mail apps and Mastodon's page show a "+" as it is.
  defp query(params), do: URI.encode_query(params, :rfc3986)
end
