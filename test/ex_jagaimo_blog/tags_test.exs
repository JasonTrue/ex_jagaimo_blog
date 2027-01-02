defmodule ExJagaimoBlog.TagsTest do
  use ExJagaimoBlog.DataCase

  alias ExJagaimoBlog.Tags

  describe "search_tag_names/2" do
    test "matches tag names containing the query, case-insensitively" do
      insert(:tag, name: "Food")
      insert(:tag, name: "Travel")

      assert Tags.search_tag_names("foo") == ["Food"]
      assert Tags.search_tag_names("FOO") == ["Food"]
    end

    test "returns an empty list for a blank query" do
      insert(:tag, name: "Food")

      assert Tags.search_tag_names("") == []
      assert Tags.search_tag_names("   ") == []
    end

    test "excludes names given via :exclude, case-insensitively" do
      insert(:tag, name: "Food")
      insert(:tag, name: "Food Photography")

      assert Tags.search_tag_names("food", exclude: ["Food"]) == ["Food Photography"]
      assert Tags.search_tag_names("food", exclude: ["food"]) == ["Food Photography"]
    end

    test "orders matches alphabetically" do
      insert(:tag, name: "Soup")
      insert(:tag, name: "Sourdough")

      assert Tags.search_tag_names("so") == ["Soup", "Sourdough"]
    end

    test "limits the number of results" do
      for n <- 1..5, do: insert(:tag, name: "Match#{n}")

      assert length(Tags.search_tag_names("match", limit: 3)) == 3
    end

    test "matches a tag regardless of which blog's posts use it, or whether any post uses it at all" do
      # Tags are a single global table, not scoped per blog -- a tag
      # doesn't need a post on the current blog (or any post at all) to
      # be a valid suggestion.
      insert(:tag, name: "UnusedTag")

      assert Tags.search_tag_names("unused") == ["UnusedTag"]
    end

    test "escapes % and _ in the query so they match literally, not as SQL wildcards" do
      insert(:tag, name: "50% Off")
      insert(:tag, name: "50X Off")

      assert Tags.search_tag_names("50%") == ["50% Off"]
    end
  end

  describe "tag cloud sizes" do
    defp sizes(blog),
      do: blog |> Tags.list_ranked_tags_by_blog() |> Tags.normalize_tag_sizes() |> Enum.sort()

    test "range from 0 to 10 by how often each tag is used" do
      blog = insert(:blog)
      [food, travel] = for name <- ~w(Food Travel), do: insert(:tag, name: name)
      insert(:post, blog: blog, tags: [food, travel])
      insert(:post, blog: blog, tags: [travel])
      assert [{"Food", small}, {"Travel", large}] = sizes(blog)
      assert {small, large} == {0.0, 10.0}
    end

    test "are all in the middle when every tag is used equally often" do
      blog = insert(:blog)
      insert(:post, blog: blog, tags: [insert(:tag, name: "Food")])
      assert sizes(blog) == [{"Food", 5.0}]
      insert(:post, blog: blog, tags: [insert(:tag, name: "Travel")])
      assert sizes(blog) == [{"Food", 5.0}, {"Travel", 5.0}]
    end
  end
end
