defmodule ExJagaimoBlog.ReadingTimeTest do
  use ExUnit.Case, async: true

  alias ExJagaimoBlog.ReadingTime

  defp words(count), do: "<p>" <> String.duplicate("soup ", count) <> "</p>"

  test "is rounded to the nearest minute, and at least one" do
    assert ReadingTime.minutes(words(5)) == 1
    assert ReadingTime.minutes(words(230 * 4)) == 4
  end

  test "counts Japanese by character, since it has no spaces between words" do
    assert ReadingTime.minutes("<p>" <> String.duplicate("じゃが芋", 500) <> "</p>") == 4
  end

  test "adds up mixed languages" do
    story = words(230 * 2) <> "<p>" <> String.duplicate("芋", 1000) <> "</p>"
    assert ReadingTime.minutes(story) == 4
  end

  test "markup isn't counted, and neighbouring paragraphs aren't run together" do
    story = String.duplicate(~s(<p class="a b c d e f">soup</p>), 230 * 3)
    assert ReadingTime.minutes(story) == 3
  end

  test "is nil when there's nothing to read" do
    for story <- [nil, "", ~s(<p> </p><img src="a.png">)], do: refute(ReadingTime.minutes(story))
  end
end
