defmodule ExJagaimoBlogWeb.LayoutHTMLTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  defp render_root(assigns) do
    assigns
    |> Map.put_new(:conn, build_conn())
    |> Map.put_new(:inner_content, "")
    |> ExJagaimoBlogWeb.Layouts.root()
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  test "includes an atom feed discovery link using the page title" do
    html = render_root(%{title: "My Page"})

    assert html =~
             ~s(<link rel="alternate" type="application/atom+xml" title="My Page" href="/feed.atom">)
  end

  test "the discovery link falls back to the generic title when none is assigned" do
    html = render_root(%{})

    assert html =~
             ~s(<link rel="alternate" type="application/atom+xml" title="JagaimoBlog" href="/feed.atom">)
  end
end
