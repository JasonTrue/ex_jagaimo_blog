defmodule ExJagaimoBlog.SocialCards do
  @moduledoc """
  Auto-generates the description/representative-image fallbacks used to
  build a post's OpenGraph/Twitter/Pinterest card metadata, for when the
  post's own `summary`/`social_image_url` fields (a manual override, not
  yet wired up to the post editor) are blank.
  """

  alias ExJagaimoBlog.Blogs.Post

  @summary_max_length 160

  @doc """
  A short plain-text summary of `post.story`, suitable for a card's
  description -- see `summarize_text/1`.
  """
  def generate_summary(%Post{story: story}), do: summarize_text(story)

  @doc """
  A short plain-text summary of an HTML string (a post's `story`, or a
  user's `bio`) -- HTML stripped, whitespace collapsed, truncated to
  #{@summary_max_length} characters at a word boundary with a trailing
  "…" if it was cut short. `nil` if `html` is blank, unparseable, or has
  no text content at all.
  """
  def summarize_text(html) when html in [nil, ""], do: nil

  def summarize_text(html) do
    case Floki.parse_fragment(html) do
      {:ok, parsed} ->
        parsed
        |> Floki.text()
        |> collapse_whitespace()
        |> truncate_at_word_boundary(@summary_max_length)
        |> presence()

      {:error, _reason} ->
        nil
    end
  end

  @doc """
  The first embedded image's `src` url in `post.story`, to use as the
  card's representative image -- `nil` if `story` has no `<img>` with a
  non-blank `src` at all.
  """
  def pick_representative_image_url(%Post{story: story}) when story in [nil, ""], do: nil

  def pick_representative_image_url(%Post{story: story}) do
    case Floki.parse_fragment(story) do
      {:ok, parsed} ->
        parsed
        |> Floki.find("img")
        |> Enum.flat_map(&Floki.attribute(&1, "src"))
        |> Enum.find(&(&1 not in [nil, ""]))

      {:error, _reason} ->
        nil
    end
  end

  defp collapse_whitespace(text), do: text |> String.trim() |> String.replace(~r/\s+/, " ")

  defp presence(""), do: nil
  defp presence(text), do: text

  defp truncate_at_word_boundary(text, max_length) do
    if String.length(text) <= max_length do
      text
    else
      text
      |> String.slice(0, max_length)
      |> String.replace(~r/\s*\S*$/, "")
      |> Kernel.<>("…")
    end
  end
end
