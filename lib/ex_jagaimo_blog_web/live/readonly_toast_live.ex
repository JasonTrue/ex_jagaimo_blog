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
  alias Phoenix.LiveView.JS

  # How long the "back to normal" toast stays on screen after readonly mode
  # is disabled before it removes itself.
  @restored_toast_duration_ms 3_000

  def mount(_params, _session, socket) do
    if connected?(socket), do: Readonly.subscribe()

    {:ok, assign(socket, enabled?: Readonly.enabled?(), show_restored_toast?: false)}
  end

  # Only a live enabled -> disabled transition shows the restored toast --
  # not disable/0 running again while already disabled (e.g. a duplicate
  # call, or this LiveView mounting after the transition already happened).
  def handle_info(
        {:readonly_mode_changed, false},
        %{assigns: %{enabled?: true}} = socket
      ) do
    Process.send_after(self(), :hide_restored_toast, @restored_toast_duration_ms)
    {:noreply, assign(socket, enabled?: false, show_restored_toast?: true)}
  end

  def handle_info({:readonly_mode_changed, enabled?}, socket) do
    {:noreply, assign(socket, enabled?: enabled?)}
  end

  def handle_info(:hide_restored_toast, socket) do
    {:noreply, assign(socket, show_restored_toast?: false)}
  end

  def render(assigns) do
    ~H"""
    <div
      :if={@enabled?}
      id="readonly-mode-toast"
      role="alert"
      phx-mounted={slide_in()}
      phx-remove={slide_out()}
      class="fixed bottom-4 right-4 z-50 max-w-sm rounded-lg bg-warning text-warning-content shadow-lg p-4 text-sm flex items-center gap-2"
    >
      <span>{message()}</span>
      <span class="hero-sparkles size-5 shrink-0 readonly-toast-sparkle" aria-hidden="true"></span>
    </div>
    <div
      :if={@show_restored_toast?}
      id="readonly-restored-toast"
      role="status"
      phx-mounted={slide_in()}
      phx-remove={slide_out()}
      class="fixed bottom-4 right-4 z-50 max-w-sm rounded-lg bg-blue-600 text-white shadow-lg p-4 text-sm flex items-center gap-2"
    >
      <span>{restored_message()}</span>
      <span
        class="hero-arrow-up-circle-solid size-10 shrink-0 text-sky-300 readonly-restored-toast-icon"
        aria-hidden="true"
      ></span>
    </div>
    """
  end

  # Both toasts slide up from below the viewport edge as they appear, and
  # slide back down as they're removed -- phx-mounted/phx-remove drive these
  # since a plain CSS @keyframes animation never plays on exit: LiveView
  # removes the element from the DOM as soon as its :if condition goes
  # false, before any exit animation could run.
  defp slide_in do
    JS.show(
      transition:
        {"transition-transform duration-300 ease-out", "translate-y-full", "translate-y-0"}
    )
  end

  defp slide_out do
    JS.hide(
      time: 300,
      transition:
        {"transition-transform duration-300 ease-in", "translate-y-0", "translate-y-full"}
    )
  end

  defp message do
    gettext(
      "We're currently updating our servers. Creating and editing posts and comments, and other dynamic features, will be temporarily disabled."
    )
  end

  defp restored_message do
    gettext("All systems go!")
  end
end
