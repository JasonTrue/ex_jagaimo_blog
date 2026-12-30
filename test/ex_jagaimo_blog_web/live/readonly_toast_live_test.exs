defmodule ExJagaimoBlogWeb.ReadonlyToastLiveTest do
  # ExJagaimoBlog.Readonly holds process-independent global state, so this
  # can't run concurrently with itself or anything else touching it.
  use ExJagaimoBlogWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias ExJagaimoBlog.Readonly

  # Substring only, and no apostrophe -- the rendered HTML HTML-escapes
  # "We're" to "We&#39;re".
  @message "Creating and editing posts and comments, and other dynamic features, will be temporarily disabled."

  setup do
    on_exit(fn -> Readonly.reset!() end)
  end

  test "renders nothing when readonly mode is disabled", %{conn: conn} do
    Readonly.disable()

    {:ok, view, html} = live_isolated(conn, ExJagaimoBlogWeb.ReadonlyToastLive)

    refute html =~ @message
    refute render(view) =~ @message
  end

  test "renders the maintenance message when readonly mode is already enabled at mount", %{
    conn: conn
  } do
    Readonly.enable()

    {:ok, _view, html} = live_isolated(conn, ExJagaimoBlogWeb.ReadonlyToastLive)

    assert html =~ @message
  end

  test "shows the toast live when readonly mode is enabled after mount, and hides it again when disabled",
       %{conn: conn} do
    Readonly.disable()
    {:ok, view, html} = live_isolated(conn, ExJagaimoBlogWeb.ReadonlyToastLive)
    refute html =~ @message

    Readonly.enable()
    assert render(view) =~ @message

    Readonly.disable()
    refute render(view) =~ @message
  end
end
