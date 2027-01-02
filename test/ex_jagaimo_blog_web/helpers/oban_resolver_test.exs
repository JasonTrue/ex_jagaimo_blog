defmodule ExJagaimoBlogWeb.ObanResolverTest do
  # async: false -- ExJagaimoBlog.Readonly holds process-independent global state.
  use ExJagaimoBlogWeb.ConnCase, async: false

  alias ExJagaimoBlog.Accounts.Scope
  alias ExJagaimoBlogWeb.ObanResolver

  setup do
    on_exit(fn -> ExJagaimoBlog.Readonly.reset!() end)
  end

  test "allows job actions normally, but not in readonly mode" do
    assert ObanResolver.resolve_access(%{id: 1}) == :all

    ExJagaimoBlog.Readonly.enable()
    assert ObanResolver.resolve_access(%{id: 1}) == :read_only
  end

  test "exposes only the user's id to the client-visible session", %{conn: conn} do
    user = insert(:user, is_admin: true)
    conn = Plug.Conn.assign(conn, :current_scope, Scope.for_user(user))

    assert ObanResolver.resolve_user(conn) == %{id: user.id}
  end
end
