defmodule ExJagaimoBlogWeb.Plugs.ReadonlyGuardTest do
  # ExJagaimoBlog.Readonly holds process-independent global state, so this
  # can't run concurrently with itself or anything else touching it.
  use ExJagaimoBlogWeb.ConnCase, async: false

  alias ExJagaimoBlog.Readonly
  alias ExJagaimoBlogWeb.Plugs.ReadonlyGuard

  setup do
    on_exit(fn -> Readonly.reset!() end)
  end

  test "passes the conn through unchanged when readonly mode is disabled", %{conn: conn} do
    Readonly.disable()

    result = ReadonlyGuard.reject_if_enabled(conn, "/posts")

    refute result.halted
    assert result == conn
  end

  test "halts with a flash and redirect when readonly mode is enabled", %{conn: conn} do
    Readonly.enable()

    result =
      conn
      |> Plug.Test.init_test_session(%{})
      |> Phoenix.Controller.fetch_flash()
      |> ReadonlyGuard.reject_if_enabled("/posts")

    assert result.halted
    assert redirected_to(result) == "/posts"
    assert Phoenix.Flash.get(result.assigns.flash, :error) =~ "temporarily"
  end
end
