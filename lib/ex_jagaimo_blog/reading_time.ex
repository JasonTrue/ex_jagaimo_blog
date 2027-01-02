defmodule ExJagaimoBlog.ReadingTime do
  @moduledoc """
  Estimates how long a post takes to read.
  """

  @words_per_minute 230
  @japanese_characters_per_minute 500
  @japanese ~r/[\p{Han}\p{Hiragana}\p{Katakana}]/u

  @doc "Whole minutes to read an HTML string, at least 1, or `nil` if it has no text."
  def minutes(html) do
    with text when text != "" <- text(html) do
      japanese = @japanese |> Regex.scan(text) |> length()
      words = @japanese |> Regex.replace(text, " ") |> String.split() |> length()

      max(1, round(words / @words_per_minute + japanese / @japanese_characters_per_minute))
    else
      _ -> nil
    end
  end

  defp text(html) do
    case Floki.parse_fragment(html || "") do
      {:ok, parsed} -> parsed |> Floki.text(sep: " ") |> String.trim()
      {:error, _reason} -> ""
    end
  end
end
