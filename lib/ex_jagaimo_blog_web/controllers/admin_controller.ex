defmodule ExJagaimoBlogWeb.AdminController do
  use ExJagaimoBlogWeb, :controller

  def index(conn, _params) do
    render(conn, "index.html", title: gettext("Admin"))
  end
end
