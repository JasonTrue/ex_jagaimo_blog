defmodule ExJagaimoBlog.Summaries.RuntimeConfigTest do
  # Not async: changes the environment.
  use ExUnit.Case, async: false

  @names ~w(ANTHROPIC_API_KEY JAGAIMOBLOG_ANTHROPIC_API_KEY)

  setup do
    original = Map.new(@names, &{&1, System.get_env(&1)})
    Enum.each(@names, &System.delete_env/1)

    on_exit(fn ->
      Enum.each(@names, &System.delete_env/1)
      original |> Map.reject(fn {_, value} -> is_nil(value) end) |> System.put_env()
    end)
  end

  defp api_key do
    "config/runtime.exs"
    |> Config.Reader.read!(env: :dev)
    |> get_in([:ex_jagaimo_blog, ExJagaimoBlog.Summaries, :api_key])
  end

  # Tools such as Claude Code pick up ANTHROPIC_API_KEY for their own use.
  test "reads the app's own variable, not the one other tools share" do
    System.put_env("ANTHROPIC_API_KEY", "shared")
    assert api_key() == nil

    System.put_env("JAGAIMOBLOG_ANTHROPIC_API_KEY", "ours")
    assert api_key() == "ours"
  end
end
