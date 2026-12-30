defmodule ExJagaimoBlogWeb.Plugs.ReadonlyGuard do
  @moduledoc """
  Rejects a content-mutating controller action while
  `ExJagaimoBlog.Readonly.enabled?/0` is true, redirecting back with a
  flash instead of letting it reach the action.

  Each controller that needs this wires it up with its own redirect
  target, since each knows its own sensible "cancel" destination:

      plug :reject_when_readonly when action in [:create, :update, :delete]

      defp reject_when_readonly(conn, _opts),
        do: ExJagaimoBlogWeb.Plugs.ReadonlyGuard.reject_if_enabled(conn, ~p"/posts")
  """

  import Plug.Conn
  import Phoenix.Controller, only: [put_flash: 3, redirect: 2]
  use Gettext, backend: ExJagaimoBlogWeb.Gettext

  alias ExJagaimoBlog.Readonly

  @spec reject_if_enabled(Plug.Conn.t(), String.t()) :: Plug.Conn.t()
  def reject_if_enabled(conn, redirect_to) do
    if Readonly.enabled?() do
      conn
      |> put_flash(:error, message())
      |> redirect(to: redirect_to)
      |> halt()
    else
      conn
    end
  end

  defp message do
    gettext(
      "We're currently updating our servers. This action is temporarily disabled. Please try again shortly."
    )
  end
end
