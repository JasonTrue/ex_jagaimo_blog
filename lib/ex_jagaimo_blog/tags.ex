defmodule ExJagaimoBlog.Tags do
  @moduledoc """
  The Tags context.
  """

  import Ecto.Query, warn: false
  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.Blogs.{Blog, Post}
  alias ExJagaimoBlog.Tags.Tag

  def list_ranked_tags_by_blog(%Blog{id: blog_id}) do
    from post in Post,
      where: post.blog_id == ^blog_id,
      inner_join: tag in assoc(post, :tags),
      group_by: [tag.id, tag.name],
      order_by: [desc: count(post.id)],
      select: {count(post.id), tag.id, tag.name}
  end

  def normalize_tag_sizes(query) do
    query
    |> limit(100)
    |> Repo.all()
    |> Enum.map(fn {count, _tag_id, tag_name} -> {:math.log10(count), tag_name} end)
    |> scale_tags()
  end

  defp scale_tags([]), do: []

  defp scale_tags([_ | _] = items) do
    {min, max} =
      items
      |> Enum.map(fn {count, _} -> count end)
      |> Enum.min_max()

    # Every tag may be used equally often, as on a blog with a single tag.
    Enum.map(items, fn {count, name} ->
      {name, if(max == min, do: 5.0, else: count / (max - min) * 10)}
    end)
  end

  def sort_tag_sizes_by_name([]) do
    []
  end

  def sort_tag_sizes_by_name([{_name, _count} | _] = items) do
    items |> Enum.sort_by(fn {name, _count} -> String.downcase(name) end)
  end

  @doc """
  Parses a comma-separated string of tag names (as submitted by the post
  form) into a list of trimmed, de-duplicated, non-blank names.
  """
  def parse_tag_names(nil), do: []

  def parse_tag_names(tag_names) when is_binary(tag_names) do
    tag_names
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq_by(&String.downcase/1)
  end

  @doc """
  Finds existing tags by name, creating any that don't exist yet.
  """
  def find_or_create_tags(names) when is_list(names) do
    Enum.map(names, &find_or_create_tag/1)
  end

  defp find_or_create_tag(name) do
    Repo.get_by(Tag, name: name) || Repo.insert!(%Tag{name: name, taggings_count: 0})
  end

  @doc """
  Tag-name suggestions for the post editor's autocomplete: names
  containing `query` (case-insensitive), alphabetical, excluding any name
  in `:exclude` (case-insensitive) -- e.g. tags already added to the post
  being edited. Tags are a single global table, not scoped per blog, so
  this deliberately doesn't filter by the current blog: a tag doesn't
  need a post on this blog (or any post at all) to be suggested.
  """
  def search_tag_names(query, opts \\ [])

  def search_tag_names(query, opts) when is_binary(query) do
    case String.trim(query) do
      "" ->
        []

      trimmed ->
        exclude = opts |> Keyword.get(:exclude, []) |> Enum.map(&String.downcase/1)
        limit = Keyword.get(opts, :limit, 10)
        pattern = "%#{escape_like(trimmed)}%"

        from(t in Tag,
          where: ilike(t.name, ^pattern),
          where: fragment("lower(?)", t.name) not in ^exclude,
          order_by: [asc: t.name],
          limit: ^limit,
          select: t.name
        )
        |> Repo.all()
    end
  end

  defp escape_like(string) do
    Regex.replace(~r/[\\%_]/, string, fn match -> "\\" <> match end)
  end
end
