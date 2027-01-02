defmodule ExJagaimoBlog.TextDelta do
  @moduledoc """
  The difference between two HTML texts, compared one tag or run of text at a
  time. A delta is a list that can be stored as JSON: a positive number keeps
  that many bytes of the original, a negative one skips them, and a string is
  new text.
  """

  def diff(from, to) do
    from
    |> split()
    |> List.myers_difference(split(to))
    |> Enum.map(fn
      {:eq, parts} -> IO.iodata_length(parts)
      {:del, parts} -> -IO.iodata_length(parts)
      {:ins, parts} -> IO.iodata_to_binary(parts)
    end)
  end

  def apply(from, delta) do
    {parts, _position} =
      Enum.map_reduce(delta, 0, fn
        text, position when is_binary(text) -> {text, position}
        count, position when count > 0 -> {binary_part(from, position, count), position + count}
        count, position -> {"", position - count}
      end)

    IO.iodata_to_binary(parts)
  end

  defp split(text), do: String.split(text, ~r/(?<=>)/)
end
