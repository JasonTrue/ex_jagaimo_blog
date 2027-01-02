defmodule ExJagaimoBlogWeb.ObanResolver do
  @moduledoc """
  Customizes the Oban dashboard. Who may open it is decided in the router.
  """
  @behaviour Oban.Web.Resolver

  # Oban Web puts this in the page's session, which is signed but readable by
  # the browser, so never return the whole user.
  @impl true
  def resolve_user(conn), do: Map.take(conn.assigns.current_scope.user, [:id])

  @impl true
  def resolve_access(_user) do
    if ExJagaimoBlog.Readonly.enabled?(), do: :read_only, else: :all
  end
end
