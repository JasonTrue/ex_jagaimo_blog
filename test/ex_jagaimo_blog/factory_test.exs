defmodule ExJagaimoBlog.FactoryTest do
  use ExUnit.Case, async: true

  import ExJagaimoBlog.Factory

  # Random values clash now and then, which fails whichever test drew them.
  test "values that identify a record never repeat" do
    for {factory, field} <- [post: :slug, blog: :host, user: :email, tag: :name] do
      values = for _ <- 1..2_000, do: Map.fetch!(build(factory), field)
      repeats = length(values) - length(Enum.uniq(values))
      assert repeats == 0, "#{factory}.#{field} repeated #{repeats} times in 2000"
    end
  end
end
