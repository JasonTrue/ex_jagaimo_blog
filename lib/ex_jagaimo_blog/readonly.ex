defmodule ExJagaimoBlog.Readonly do
  @moduledoc """
  Site-wide maintenance read-only mode: while active, content-mutating
  requests are rejected and every connected client sees a banner saying so
  (see `ExJagaimoBlogWeb.ReadonlyToastLive`).

  Can be turned on or off two ways:

    * at runtime, via `enable/0` / `disable/0` -- e.g. from an `iex --remsh`
      session against a running release.
    * at boot, via the `READONLY_MODE` environment variable (see
      `config/runtime.exs`). This is only the *default* -- once `enable/0`
      or `disable/0` has been called, it takes precedence until the node
      restarts.

  Either way, every subscriber is notified over `Phoenix.PubSub` so clients
  can react live, without a page reload.
  """

  alias Phoenix.PubSub

  @topic "readonly_mode"
  @key {__MODULE__, :enabled}

  @doc "The PubSub topic change notifications are broadcast on, as `{:readonly_mode_changed, enabled?}`."
  def topic, do: @topic

  @doc "Subscribes the calling process to readonly-mode change notifications."
  def subscribe, do: PubSub.subscribe(ExJagaimoBlog.PubSub, @topic)

  @doc """
  Whether readonly mode is currently active.

  Reflects the last `enable/0`/`disable/0` call, or the `:readonly_mode`
  application config (set from `READONLY_MODE` at boot) if neither has
  been called yet.
  """
  def enabled? do
    case :persistent_term.get(@key, :unset) do
      :unset -> Application.get_env(:ex_jagaimo_blog, :readonly_mode, false)
      enabled? -> enabled?
    end
  end

  @doc "Activates readonly mode and notifies subscribers."
  def enable, do: set(true)

  @doc "Deactivates readonly mode and notifies subscribers."
  def disable, do: set(false)

  @doc false
  def reset!, do: :persistent_term.erase(@key)

  defp set(enabled?) do
    :persistent_term.put(@key, enabled?)
    PubSub.broadcast(ExJagaimoBlog.PubSub, @topic, {:readonly_mode_changed, enabled?})
    :ok
  end
end
