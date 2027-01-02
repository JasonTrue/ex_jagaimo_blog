defmodule ExJagaimoBlog.SocialCards do
  @moduledoc """
  Auto-generates the description/representative-image fallbacks used to
  build a post's OpenGraph/Twitter/Pinterest card metadata, for when the
  post's own `summary`/`social_image_url` fields (manual overrides) are blank.
  """

  alias ExJagaimoBlog.Blogs.Post

  @summary_max_length 160

  @doc """
  The card description for `post`: the author's own summary, else the
  AI-generated one if it still matches the post's content, else the start of
  the story.
  """
  def description_for(%Post{} = post) do
    presence(post.summary) || current_generated_summary(post) || generate_summary(post)
  end

  @doc "The AI-generated summary, or `nil` if there's none for the post's current title and story."
  def current_generated_summary(%Post{} = post) do
    if post.generated_summary_digest == content_digest(post), do: presence(post.generated_summary)
  end

  @doc "Identifies the title and story a generated summary was made from."
  def content_digest(%Post{title: title, story: story}) do
    :sha256 |> :crypto.hash([title || "", 0, story || ""]) |> Base.encode16(case: :lower)
  end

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
  def summarize_text(html) do
    if text = plain_text(html), do: truncate_text(text)
  end

  @doc "The text of an HTML string with whitespace collapsed, or `nil` if it has none."
  def plain_text(html) when html in [nil, ""], do: nil

  def plain_text(html) do
    case Floki.parse_fragment(html) do
      {:ok, parsed} -> parsed |> Floki.text() |> collapse_whitespace() |> presence()
      {:error, _reason} -> nil
    end
  end

  @doc "Collapses whitespace in plain text and limits it to a card description's length."
  def truncate_text(text) do
    text |> collapse_whitespace() |> truncate_at_word_boundary(@summary_max_length)
  end

  @doc """
  As many complete sentences from the start of `text` as fit a card's
  description, or `nil` if not even the first one does.
  """
  def fit_sentences(text) do
    text = collapse_whitespace(text)

    if String.length(text) <= @summary_max_length do
      text
    else
      case Regex.run(~r/^.*(?:[.!?](?=\s)|[。！？])/u, String.slice(text, 0, @summary_max_length)) do
        [sentences] -> sentences
        nil -> nil
      end
    end
  end

  @doc "Whether `text` fits a card's description without being cut."
  def fits?(text), do: text |> collapse_whitespace() |> String.length() <= @summary_max_length

  @doc "The card image for `post`: its chosen one, else the first in its story, else `nil`."
  def image_url_for(%Post{} = post),
    do: presence(post.social_image_url) || pick_representative_image_url(post)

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

  defp presence(blank) when blank in [nil, ""], do: nil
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
