defmodule ExJagaimoBlogWeb.ErrorHTMLTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  test "renders 404.html" do
    html = render_to_string("404.html")

    assert html =~ "Page not found"
    assert html =~ ~s(class="btn btn-primary")
  end

  test "renders 500.html" do
    html = render_to_string("500.html")

    assert html =~ "Something went wrong"
    assert html =~ ~s(class="btn btn-primary")
  end

  test "falls back to the plain status message for a status code without its own template" do
    assert ExJagaimoBlogWeb.ErrorHTML.render("403.html", %{}) == "Forbidden"
  end

  defp render_to_string(template) do
    ExJagaimoBlogWeb.ErrorHTML.render(template, %{})
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end
end
