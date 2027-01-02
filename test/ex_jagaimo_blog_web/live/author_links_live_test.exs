defmodule ExJagaimoBlogWeb.AuthorLinksLiveTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlog.Accounts
  alias ExJagaimoBlogWeb.AuthorLinksLive

  defp mount_for(conn, user) do
    {:ok, view, _html} = live_isolated(conn, AuthorLinksLive, session: %{"user_id" => user.id})
    view
  end

  defp saved_urls(user), do: Enum.map(Accounts.get_user!(user.id).links, & &1.url)

  defp with_links(urls) do
    {:ok, user} =
      Accounts.update_user_links(insert(:user), %{"links" => Enum.map(urls, &%{"url" => &1})})

    user
  end

  test "an author can add a link and save it", %{conn: conn} do
    user = insert(:user)
    view = mount_for(conn, user)
    view |> element("button", "Add a link") |> render_click()

    html =
      view
      |> form("#author-links-form", user: %{links: %{"0" => %{url: "github.com/me"}}})
      |> render_submit()

    assert html =~ "Links saved."
    assert saved_urls(user) == ["https://github.com/me"]
  end

  test "a wrong address is explained, and nothing is saved", %{conn: conn} do
    user = with_links(["https://a.example"])

    html =
      conn
      |> mount_for(user)
      |> form("#author-links-form", user: %{links: %{"0" => %{url: "javascript:alert(1)"}}})
      |> render_submit()

    assert html =~ "must be a web address"
    refute html =~ "Links saved."
    assert saved_urls(user) == ["https://a.example"]
  end

  test "links can be moved and removed without losing unsaved typing", %{conn: conn} do
    user = with_links(["https://a.example", "https://b.example", "https://c.example"])
    view = mount_for(conn, user)

    view
    |> form("#author-links-form", user: %{links: %{"2" => %{label: "Typed"}}})
    |> render_change()

    view |> element("button[phx-click=move][phx-value-index='2']", "Move up") |> render_click()
    view |> element("button[phx-click=remove][phx-value-index='0']") |> render_click()
    view |> form("#author-links-form") |> render_submit()

    assert [%{label: "Typed", url: "https://c.example"}, %{url: "https://b.example"}] =
             Accounts.get_user!(user.id).links
  end

  test "every link can be removed, and rows left empty are ignored", %{conn: conn} do
    user = with_links(["https://a.example"])
    view = mount_for(conn, user)
    view |> element("button[phx-click=remove]") |> render_click()
    view |> element("button", "Add a link") |> render_click()
    view |> form("#author-links-form") |> render_submit()

    assert saved_urls(user) == []
  end
end
