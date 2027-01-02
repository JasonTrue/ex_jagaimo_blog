defmodule ExJagaimoBlogWeb.TagEditorLive do
  @moduledoc """
  Live tag editor for the post form: type a name, get autocomplete
  suggestions from every tag on the site (tags are a single global table,
  not scoped per blog -- a tag doesn't need to already exist on the
  current blog to be added), and add one tag at a time (Enter, or click
  a suggestion) instead of typing a whole comma-separated list at once.

  Embedded into the controller-rendered post form via
  `Phoenix.LiveView.Controller.live_render/3`, as a DOM *sibling* of the
  plain `<form>` it feeds -- same reason as `ImageUploadLive`'s
  `post_embed` mount: this component renders its own `<form>` for
  suggest/add, and HTML doesn't allow a nested form. It feeds the
  surrounding form a single hidden `post[tags]` input associated with it
  via the HTML `form` attribute rather than DOM nesting, so the backend
  contract (a comma-separated `tags` param, parsed by
  `ExJagaimoBlog.Tags.parse_tag_names/1`) is unchanged -- tags are
  persisted exactly like before, only when the surrounding form is
  submitted, not by this LiveView itself.

  Session:

    * `"user_id"`, `"blog_id"` -- for the author/admin authorization
      check, same as `ImageUploadLive`.
    * `"form_id"` -- the surrounding `<form>`'s `id`, so the hidden input
      this component renders can be associated with it despite not being
      a DOM descendant.
    * `"pending_tags"` -- the post's current tags (or, on a validation-
      failure re-render of the edit form, the just-submitted, not-yet-
      persisted tags), as the same comma-separated string
      `ExJagaimoBlogWeb.PostController` already computes for
      `@tags_input`. Reusing that existing assign (rather than fetching
      the post directly here) means a validation failure elsewhere on
      the form doesn't discard tags the author just added live.
  """
  use ExJagaimoBlogWeb, :live_view

  alias ExJagaimoBlog.Accounts
  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Tags

  @suggestion_limit 10

  def mount(_params, session, socket) do
    with {:ok, user} <- fetch_record(&Accounts.get_user!/1, session["user_id"]),
         {:ok, blog} <- fetch_record(&Blogs.get_blog!/1, session["blog_id"]),
         true <- Blogs.author?(user, blog) || user.is_admin do
      socket =
        assign(socket,
          authorized?: true,
          form_id: session["form_id"],
          tags: Tags.parse_tag_names(session["pending_tags"]),
          query: "",
          suggestions: []
        )

      {:ok, socket}
    else
      _ -> {:ok, assign(socket, authorized?: false)}
    end
  end

  defp fetch_record(_get_fn, nil), do: :error

  defp fetch_record(get_fn, id) do
    {:ok, get_fn.(id)}
  rescue
    Ecto.NoResultsError -> :error
  end

  def handle_event("suggest", %{"name" => value}, socket) do
    {:noreply, assign(socket, query: value, suggestions: suggestions_for(socket, value))}
  end

  def handle_event("add_tag", %{"name" => name}, socket) do
    socket =
      socket
      |> add_tag(name)
      |> assign(query: "", suggestions: [])

    {:noreply, socket}
  end

  def handle_event("remove_tag", %{"name" => name}, socket) do
    {:noreply, assign(socket, tags: Enum.reject(socket.assigns.tags, &(&1 == name)))}
  end

  defp suggestions_for(socket, value) do
    Tags.search_tag_names(value, exclude: socket.assigns.tags, limit: @suggestion_limit)
  end

  defp add_tag(socket, name) do
    case normalize_new_tag(name, socket.assigns.tags) do
      nil -> socket
      tag_name -> assign(socket, tags: socket.assigns.tags ++ [tag_name])
    end
  end

  # Strips commas rather than rejecting the input outright: since tags
  # are now added one at a time, there's no reason to let a lingering
  # comma (muscle memory from the old comma-separated field) silently
  # split into extra tags once this joins the rest with "," for
  # submission.
  defp normalize_new_tag(name, existing) do
    trimmed = name |> to_string() |> String.replace(",", "") |> String.trim()

    cond do
      trimmed == "" -> nil
      Enum.any?(existing, &(String.downcase(&1) == String.downcase(trimmed))) -> nil
      true -> trimmed
    end
  end

  def render(%{authorized?: false} = assigns) do
    ~H"""
    <p class="text-error">{gettext("You are not authorized to edit tags here.")}</p>
    """
  end

  def render(assigns) do
    ~H"""
    <div id="tag-editor" class="space-y-2">
      <input type="hidden" id="post_tags" name="post[tags]" form={@form_id} value={Enum.join(@tags, ",")} />

      <label for="tag-editor-input" class="label mb-1">{gettext("Add a tag")}</label>

      <div class="flex flex-wrap gap-1">
        <span :for={tag <- @tags} class="badge badge-warning gap-1">
          {tag}
          <button
            type="button"
            phx-click="remove_tag"
            phx-value-name={tag}
            aria-label={gettext("Remove %{tag}", tag: tag)}
            class="leading-none"
          >
            &times;
          </button>
        </span>
      </div>

      <form id="tag-editor-form" phx-submit="add_tag" phx-change="suggest" class="relative" autocomplete="off">
        <input
          type="text"
          id="tag-editor-input"
          name="name"
          value={@query}
          placeholder={gettext("Add a tag")}
          phx-debounce="200"
          class="input input-bordered input-sm w-full max-w-xs"
        />

        <ul
          :if={@suggestions != []}
          class="menu bg-base-200 rounded-box absolute z-10 w-full max-w-xs shadow"
        >
          <li :for={suggestion <- @suggestions}>
            <button type="button" phx-click="add_tag" phx-value-name={suggestion}>
              {suggestion}
            </button>
          </li>
        </ul>
      </form>
    </div>
    """
  end
end
