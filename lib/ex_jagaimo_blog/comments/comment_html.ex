defmodule ExJagaimoBlog.Comments.CommentHTML do
  @moduledoc """
  Makes a comment's HTML safe to show. Strangers wrote it, so it's written out
  afresh from what was parsed, with only the elements listed here.
  """
  use Gettext, backend: ExJagaimoBlogWeb.Gettext

  @formatting ~w(p b i em strong strike s blockquote ul ol li pre code)
  @dropped ~w(script style iframe object embed svg math template noscript title textarea)
  @email ~r/[\w.+-]+@[\w-]+(\.[\w-]+)+/u

  @doc "The comment as safe HTML, without email addresses."
  def clean(html) do
    case Floki.parse_fragment(html || "") do
      {:ok, nodes} -> nodes |> write() |> IO.iodata_to_binary()
      {:error, _reason} -> escape(html)
    end
  end

  defp write(nodes) when is_list(nodes), do: Enum.map(nodes, &write/1)
  defp write(text) when is_binary(text), do: escape(text)
  defp write({"br", _attributes, _children}), do: "<br>"

  defp write({"a", attributes, children}) do
    with {_, href} <- List.keyfind(attributes, "href", 0),
         %URI{scheme: scheme, host: <<_, _::binary>>} when scheme in ["http", "https"] <-
           parse(href),
         false <- href =~ @email do
      [~s(<a href="), escape(href), ~s(" rel="nofollow ugc noopener">), write(children), "</a>"]
    else
      _ -> write(children)
    end
  end

  defp write({tag, _attributes, children}) when tag in @formatting,
    do: ["<", tag, ">", write(children), "</", tag, ">"]

  defp write({tag, _attributes, _children}) when tag in @dropped, do: ""
  defp write({_tag, _attributes, children}), do: write(children)
  defp write(_comment_or_declaration), do: ""

  # Old links can hold characters that URI.new/1 rejects, such as spaces.
  defp parse(href), do: href |> String.trim() |> URI.parse()

  defp escape(text) do
    text
    |> String.replace(@email, gettext("[email hidden]"))
    |> Plug.HTML.html_escape()
  end
end
