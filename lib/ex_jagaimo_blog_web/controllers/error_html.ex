defmodule ExJagaimoBlogWeb.ErrorHTML do
  use ExJagaimoBlogWeb, :html

  embed_templates "error_html/*"

  # embed_templates/1 names each generated function after its file
  # (e.g. "404.html.heex" becomes :"404"/1), not a render/2 clause, so
  # render/2 has to dispatch to them by hand. Any status code without
  # its own template above (e.g. 403) falls back to the plain status
  # message, same as Phoenix's own default: "403.html" becomes
  # "Forbidden".
  def render("404.html", assigns), do: apply(__MODULE__, :"404", [assigns])
  def render("500.html", assigns), do: apply(__MODULE__, :"500", [assigns])

  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end
end
