defmodule ExJagaimoBlogWeb.AuthorLinksLive do
  @moduledoc """
  Lets an author add, edit, reorder and remove their links.

  Embedded in the account settings page, whose controller sets the session's
  `"user_id"` to the logged-in user. Nothing is stored until they save.
  """
  use ExJagaimoBlogWeb, :live_view

  alias ExJagaimoBlog.Accounts

  # The "_unused" fields stop an empty new row from showing errors already.
  @new_row %{"label" => "", "url" => "", "_unused_label" => "", "_unused_url" => ""}

  def mount(_params, %{"user_id" => user_id}, socket) do
    {:ok, socket |> assign(:user, Accounts.get_user!(user_id)) |> show_saved()}
  end

  def handle_event("validate", params, socket), do: {:noreply, edit(socket, rows(params))}

  def handle_event("add", _params, socket),
    do: {:noreply, edit(socket, socket.assigns.rows ++ [@new_row])}

  def handle_event("remove", %{"index" => index}, socket),
    do: {:noreply, edit(socket, List.delete_at(socket.assigns.rows, String.to_integer(index)))}

  def handle_event("move", %{"index" => index, "by" => by}, socket) do
    index = String.to_integer(index)
    to = index + String.to_integer(by)

    if to in 0..(length(socket.assigns.rows) - 1)//1,
      do: {:noreply, edit(socket, Enum.slide(socket.assigns.rows, index, to))},
      else: {:noreply, socket}
  end

  def handle_event("save", params, socket) do
    rows = params |> rows() |> Enum.reject(&(blank?(&1["label"]) and blank?(&1["url"])))

    case Accounts.update_user_links(socket.assigns.user, %{"links" => rows}) do
      {:ok, user} ->
        {:noreply, socket |> assign(:user, user) |> show_saved() |> assign(:saved?, true)}

      {:error, changeset} ->
        {:noreply, assign(socket, rows: rows, form: to_form(changeset))}
    end
  end

  defp show_saved(socket) do
    edit(socket, Enum.map(socket.assigns.user.links, &%{"label" => &1.label, "url" => &1.url}))
  end

  defp edit(socket, rows) do
    form =
      socket.assigns.user
      |> Accounts.change_user_links(%{"links" => rows})
      |> to_form(action: :validate)

    assign(socket, rows: rows, form: form, saved?: false)
  end

  defp rows(params) do
    (get_in(params, ["user", "links"]) || %{})
    |> Enum.sort_by(fn {index, _row} -> String.to_integer(index) end)
    |> Enum.map(fn {_index, row} -> Map.delete(row, "_persistent_id") end)
  end

  defp blank?(value), do: String.trim(value || "") == ""

  def render(assigns) do
    ~H"""
    <.form for={@form} id="author-links-form" phx-change="validate" phx-submit="save" class="space-y-3">
      <p class="text-sm opacity-70">
        {gettext("Shown on your author page and beside your name on your posts.")}
      </p>

      <.inputs_for :let={link} field={@form[:links]}>
        <div class="rounded border border-base-300 p-3 space-y-2">
          <.input field={link[:url]} label={gettext("Web address")} placeholder="https://" phx-debounce="300" />
          <.input
            field={link[:label]}
            label={gettext("Label (optional)")}
            placeholder={gettext("Uses the service or site name if left blank")}
            phx-debounce="300"
          />
          <div class="flex gap-1">
            <button
              type="button"
              phx-click="move"
              phx-value-index={link.index}
              phx-value-by="-1"
              disabled={link.index == 0}
              class="btn btn-ghost btn-xs"
            >
              {gettext("Move up")}
            </button>
            <button
              type="button"
              phx-click="move"
              phx-value-index={link.index}
              phx-value-by="1"
              disabled={link.index == length(@rows) - 1}
              class="btn btn-ghost btn-xs"
            >
              {gettext("Move down")}
            </button>
            <button
              type="button"
              phx-click="remove"
              phx-value-index={link.index}
              class="btn btn-ghost btn-xs text-error"
            >
              {gettext("Remove")}
            </button>
          </div>
        </div>
      </.inputs_for>

      <div class="flex items-center gap-2">
        <button :if={length(@rows) < 20} type="button" phx-click="add" class="btn btn-sm">
          {gettext("Add a link")}
        </button>
        <.button>{gettext("Save links")}</.button>
        <span :if={@saved?} role="status" class="text-sm text-success">{gettext("Links saved.")}</span>
      </div>
    </.form>
    """
  end
end
