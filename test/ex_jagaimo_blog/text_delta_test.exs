defmodule ExJagaimoBlog.TextDeltaTest do
  use ExUnit.Case, async: true

  alias ExJagaimoBlog.TextDelta

  @story Enum.map_join(1..40, &"<p>Paragraph #{&1} about じゃがいも. It's <em>good</em>.</p>")

  defp round_trip(from, to) do
    delta = TextDelta.diff(from, to)
    assert delta |> Jason.encode!() |> Jason.decode!() |> then(&TextDelta.apply(from, &1)) == to
    delta
  end

  test "rebuilds the other text exactly" do
    edited =
      @story |> String.replace("Paragraph 3 ", "Bit 3 ") |> String.replace("Paragraph 30", "芋")

    for {from, to} <- [
          {@story, edited},
          {edited, @story},
          {"", @story},
          {@story, ""},
          {"", ""},
          {"<p>あ</p>", "<p>い</p>"},
          {"no tags", "no  tags\n"}
        ],
        do: round_trip(from, to)
  end

  test "is small when changes are small, even if they're far apart" do
    edited =
      @story |> String.replace("Paragraph 3 ", "Bit 3 ") |> String.replace("Paragraph 30", "芋")

    assert @story |> round_trip(edited) |> Jason.encode!() |> byte_size() < 250
  end
end
