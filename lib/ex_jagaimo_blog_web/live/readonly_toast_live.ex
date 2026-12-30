defmodule ExJagaimoBlogWeb.ReadonlyToastLive do
  @moduledoc """
  A tiny, always-mounted LiveView embedded in the root layout (see
  `ExJagaimoBlogWeb.Layouts.root/1`) so every open page -- whether or not
  it has a LiveView of its own -- gets a live connection that can show or
  hide the maintenance-mode toast the instant
  `ExJagaimoBlog.Readonly.enable/0` or `disable/0` runs, without a page
  reload.
  """
  use Phoenix.LiveView
  use Gettext, backend: ExJagaimoBlogWeb.Gettext

  alias ExJagaimoBlog.Readonly

  def mount(_params, _session, socket) do
    if connected?(socket), do: Readonly.subscribe()

    {:ok, assign(socket, enabled?: Readonly.enabled?())}
  end

  def handle_info({:readonly_mode_changed, enabled?}, socket) do
    {:noreply, assign(socket, enabled?: enabled?)}
  end

  def render(assigns) do
    ~H"""
    <div
      :if={@enabled?}
      id="readonly-mode-toast"
      role="alert"
      class="fixed bottom-4 right-4 z-50 max-w-sm rounded-lg bg-warning text-warning-content shadow-lg p-4 text-sm flex items-center gap-2"
    >
      <span>{message()}</span>
      <span class="hero-sparkles size-5 shrink-0 readonly-toast-sparkle" aria-hidden="true"></span>
    </div>
    """
  end

  defp message do
    gettext(
      "We're currently updating our servers. Creating and editing posts and comments, and other dynamic features, will be temporarily disabled."
    )
  end
end
